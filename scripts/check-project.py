#!/usr/bin/env python3
"""Check the shipping targets, Swift layer boundaries and local-only agent files."""
import json
import re
from pathlib import Path
import subprocess
import sys
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "VibePomodoro.xcodeproj"
errors = []


def output(*args):
    result = subprocess.run(args, cwd=ROOT, text=True, capture_output=True)
    if result.returncode:
        sys.exit(result.stderr or result.stdout or f"{args[0]} failed")
    return result.stdout


objects = json.loads(output("plutil", "-convert", "json", "-o", "-", PROJECT / "project.pbxproj"))["objects"]
project, = [obj for obj in objects.values() if obj["isa"] == "PBXProject"]
targets = [objects[key] for key in project["targets"]]
test_products = {"com.apple.product-type.bundle.unit-test", "com.apple.product-type.bundle.ui-testing"}
products = {t["name"]: t["productType"] for t in targets if t["productType"] not in test_products}
if products != {"VibePomodoro": "com.apple.product-type.application",
                "VibePomodoroLiveActivity": "com.apple.product-type.app-extension"}:
    errors.append(f"Unexpected shipping targets: {products}")

schemes = sorted(p.stem for p in (PROJECT / "xcshareddata/xcschemes").glob("*.xcscheme"))
if schemes != ["VibePomodoro"]:
    errors.append(f"Unexpected shared schemes: {schemes}")

for config in (o for o in objects.values() if o["isa"] == "XCBuildConfiguration"):
    settings = config["buildSettings"]
    if settings.get("SDKROOT", "iphoneos") != "iphoneos" or settings.get("SUPPORTS_MACCATALYST") == "YES":
        errors.append(f"{config['name']}: unexpected platform")
    if set(settings.get("SUPPORTED_PLATFORMS", "").split()) - {"iphoneos", "iphonesimulator"}:
        errors.append(f"{config['name']}: expected iOS platforms")

local_files = output("git", "ls-files", "-ci", "--exclude-per-directory=.gitignore").splitlines()
errors.extend(f"Tracked file matched by an ignore rule: {path}" for path in local_files)

# Resolve sources added to the widget from the app's synchronized group as well.
widget = next((target for target in targets if target["name"] == "VibePomodoroLiveActivity"), None)
if widget is None:
    sys.exit("\n".join(errors))
widget_files = set()
for group_id in widget["fileSystemSynchronizedGroups"]:
    widget_files.update((ROOT / objects[group_id]["path"]).rglob("*.swift"))
for group in (o for o in objects.values() if o["isa"] == "PBXFileSystemSynchronizedRootGroup"):
    for exception_id in group.get("exceptions", []):
        exception = objects[exception_id]
        if objects[exception["target"]]["name"] == widget["name"]:
            paths = {ROOT / group["path"] / p for p in exception["membershipExceptions"] if p.endswith(".swift")}
            widget_files.symmetric_difference_update(paths)

# The compiler's parser excludes comments and ordinary string literals.
# Inspect named references only; type checking and the iOS build cover target membership.
for path in sorted(widget_files | set((ROOT / "VibePomodoro").rglob("*.swift"))):
    relative = path.relative_to(ROOT)
    forbidden = set()
    if path in widget_files:
        forbidden.update(("SessionSnapshot", "PomodoroStore", "PomodoroEngine", "TimelineView", "UserDefaults"))
    if relative.parts[:2] in {("VibePomodoro", "Screens"), ("VibePomodoro", "Shared")} or relative.name == "ContentView.swift":
        forbidden.add("PomodoroEngine")
    tree = output("xcrun", "swiftc", "-frontend", "-dump-parse", relative)
    names = set(re.findall(r'\((?:type_unqualified_ident\b[^\n]*? id|unresolved_decl_ref_expr\b[^\n]*? name)="(\w+)"', tree))
    if relative != Path("VibePomodoro/VibePomodoroApp.swift") and re.search(
        r'call_expr[^\n]*\n\s*\((?:unresolved_dot_expr[^\n]*field="init"[^\n]*\n\s*\()?unresolved_decl_ref_expr[^\n]*name="PomodoroStore"',
        tree,
    ):
        errors.append(f"{relative}: inject the app's process store")
    for name in sorted(names & forbidden):
        errors.append(f"{relative}: {name} crosses a presentation boundary")

# Check repository-local links and image sources in published Markdown.
for document in (ROOT / "README.md", *(ROOT / "docs").rglob("*.md")):
    content = document.read_text()
    links = re.findall(r'\[[^\]]*\]\(([^()\s]+)\)|<img\b[^>]*?\bsrc="([^"]+)"', content)
    for markdown, image in links:
        target = urlsplit(markdown or image)
        if not target.scheme and not target.netloc and target.path:
            if not (document.parent / unquote(target.path)).exists():
                errors.append(f"{document.relative_to(ROOT)}: missing {target.path}")

if errors:
    sys.exit("\n".join(errors))
print("Project boundaries passed.")
