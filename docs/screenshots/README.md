# Screenshot gallery

The 21 app screenshots are untouched simulator captures from an iPhone 18 Pro on iOS 27.2, taken on 18 November 2026. The nine [Live Activity](#live-activity) images come from the same simulator on 5 and 7 December 2026 and are cropped, except StandBy, which is a full screenshot from my iPhone 14 Pro. The sessions and history in them are generated test data. The [README](../../README.md) and the [design notes](../design-notes.md) each use a few of them.

## Capture environment

| Detail | Value |
| --- | --- |
| App source revision | `b2b141e1472d` |
| Build | Debug, `VibePomodoro` iOS scheme |
| Toolchain | Xcode 27.2, build 27B52 |
| Device | iPhone 18 Pro |
| Runtime | iOS 27.2 |
| Image size | 1206 × 2622 pixels, portrait |
| Appearance | Explicit Light and Dark launch overrides |
| Language and locale | English, `en_US` |
| Status bar | 9:41, Wi-Fi, full battery |
| Storage | Isolated `Qi.VibePomodoro.DocsPreview` UserDefaults suite |
| Notifications | UI-testing mode suppresses permission prompts; Settings uses the `allowed` permission fixture |

Rolling-window labels use the capture date, so the same fixtures show different dates on another day.

## Focus and breaks

Each phase is paused halfway through its step, so the liquid and the countdown hold still for comparison.

| Phase | Light | Dark |
| --- | :---: | :---: |
| Focus · 12:30 left in round 2 | <img src="focus-light.png" alt="Paused amber Focus vessel, light mode" width="230"> | <img src="focus-dark.png" alt="Paused amber Focus vessel, dark mode" width="230"> |
| Short Break · 02:30 left after round 1 | <img src="short-break-light.png" alt="Paused pale leaning short-break vessel, light mode" width="230"> | <img src="short-break-dark.png" alt="Paused pale leaning short-break vessel, dark mode" width="230"> |
| Long Break · 07:30 left after round 4 | <img src="long-break-light.png" alt="Paused broad jade long-break vessel, light mode" width="230"> | <img src="long-break-dark.png" alt="Paused broad jade long-break vessel, dark mode" width="230"> |

### Finishing and immersion

| Finished early · Light | Finished early · Dark | Immersive · Light |
| :---: | :---: | :---: |
| <img src="focus-finished-light.png" alt="Light early-completion summary inside the amber vessel" width="230"> | <img src="focus-finished-dark.png" alt="Dark early-completion summary inside the amber vessel" width="230"> | <img src="focus-immersive-light.png" alt="Light Focus vessel with controls, status bar, and tab bar hidden" width="230"> |

The completion images come from tapping Finish early in the Focus fixture above. That session has 37 minutes 30 seconds of focus, 5 minutes of breaks and one completed block, so the vessel reads 37m. VoiceOver reads the exact duration.

The immersive image is the same fixture after tapping the background, which hides the controls, status bar and tab bar.

## Productivity

The populated previews use the `long-extreme` UI-testing fixture, which generates 30 recent daily sessions and 11 older monthly ones. It's stress-test data, so some durations go past what the picker allows.

| Populated · Light | Populated · Dark | Rhythm and sessions · Light |
| :---: | :---: | :---: |
| <img src="productivity-light.png" alt="Light all-time summary and Week chart with generated history" width="230"> | <img src="productivity-dark.png" alt="Dark all-time summary and Week chart with generated history" width="230"> | <img src="productivity-detail-light.png" alt="Light Productivity page scrolled to the Week chart and recent-session rows" width="230"> |

The overview images start at the top of the page. The detail image is scrolled down to Rhythm and Sessions.

### Ranges and selection

| Month | Year | Selected day |
| :---: | :---: | :---: |
| <img src="productivity-month-light.png" alt="Thirty daily stacked bars in the rolling Month window" width="230"> | <img src="productivity-year-light.png" alt="Twelve monthly stacked bars in the rolling Year window" width="230"> | <img src="productivity-selected-light.png" alt="Wednesday 18 November selected, with one matching session and other bars dimmed" width="230"> |

These three keep the detail view's scroll position. The selected day is 18 November in Week, with its one session listed below the chart.

### Empty history

| Light | Dark |
| :---: | :---: |
| <img src="productivity-empty-light.png" alt="Light empty-history page with zero totals and no generated bars" width="230"> | <img src="productivity-empty-dark.png" alt="Dark empty-history page with zero totals and no Sessions card" width="230"> |

These launches reset the preview suite and load no history, so every total is zero and Daily Focus Avg shows a dash.

## Settings

| State | Light | Dark |
| --- | :---: | :---: |
| Default rhythm and preferences | <img src="settings-light.png" alt="Default Settings at the top, light appearance" width="230"> | <img src="settings-dark.png" alt="Default Settings at the top, dark appearance" width="230"> |
| Focus wheel expanded | <img src="settings-picker-light.png" alt="Focus duration wheel expanded beneath its row, light appearance" width="230"> | <img src="settings-picker-dark.png" alt="Focus duration wheel expanded beneath its row, dark appearance" width="230"> |

Settings shows the default rhythm, 25 / 5 / 15 minutes and four rounds, with alerts on and notification permission simulated as allowed. Display and Other are further down, out of frame.

## Live Activity

These come from revision `c1df8b94a663`, launched with the same suite, language and notification fixture as above and no appearance override. `xcrun simctl io screenshot` leaves the Dynamic Island out, so I took them with a screen capture that includes it. Each image is cropped to the card or the island with a margin of about 24 pixels. The rest of the screen is mostly wallpaper, and its Lock Screen date and home screen labels follow the simulator's system language rather than the app's English.

| Lock Screen · running Focus | Lock Screen · session complete |
| :---: | :---: |
| <img src="live-activity-lock-screen.png" alt="Lock Screen card for a running Focus step in round 2 of 4, with 11:55 left and Pause and Skip buttons" width="360"> | <img src="live-activity-lock-screen-complete.png" alt="Lock Screen card reading Complete, 4 of 4 focus blocks, and FOCUSED 1h 40m" width="360"> |

| Expanded · running Focus | Expanded · paused short break |
| :---: | :---: |
| <img src="live-activity-expanded.png" alt="Expanded Dynamic Island for a running Focus step in round 2 of 4, with 11:29 left and Pause and Skip buttons" width="360"> | <img src="live-activity-expanded-paused.png" alt="Expanded Dynamic Island for a paused short break, with Short Break over Paused, 2:30 left, and Resume and Skip buttons" width="360"> |

| Compact · running Focus | Compact · session complete |
| :---: | :---: |
| <img src="live-activity-compact.png" alt="Compact Dynamic Island with a small amber vessel and 12:14 in amber" width="186"> | <img src="live-activity-compact-complete.png" alt="Compact Dynamic Island with the jade long-break vessel and a checkmark" width="149"> |

The running Focus images use `focus-2-0.5-running`, so their countdowns differ. The paused short break uses `shortBreak-1-0.5`. For the summary I launched `longBreak-4-0.5`, went to the home screen and tapped Skip in the expanded island, which ended the session while the app was in the background.

The expanded islands were captured with a home screen folder open, which blurs the icons behind them. Without it, the edges of the top row of icons showed under the island.

The Always-On and light-card images come from revision `e756c3a34e7d` on 7 December 2026, with the same fixture. The card takes its light or dark look from the wallpaper, and these use a light emoji wallpaper with bees and clouds. Locking the simulator once from the running app shows the Always-On render, and Home from there shows the awake Lock Screen. The simulator doesn't dim the wallpaper the way a phone does, and it can't show StandBy.

| Always-On · running Focus | Lock Screen · light wallpaper |
| :---: | :---: |
| <img src="live-activity-always-on.png" alt="Always-On Lock Screen card for a running Focus step in round 2 of 4, with a deeper amber liquid, 12 and dashes for the seconds, and grayed-out Pause and Skip buttons" width="360"> | <img src="live-activity-lock-screen-light.png" alt="Light Lock Screen card on a light wallpaper for a running Focus step in round 2 of 4, with 11:54 left and Pause and Skip buttons" width="360"> |

So the StandBy image comes from my iPhone 14 Pro on iOS 27.2.1, running a Debug build of the same revision with the same fixture in its own suite. I locked the phone, put it on its side on a charger and tapped the Live Activity to fill the screen. The image is the whole screen, 2556 × 1179 pixels, uncropped.

| StandBy · running Focus |
| :---: |
| <img src="live-activity-standby.png" alt="StandBy on an iPhone 14 Pro, with Focus and Round 2 of 4 at the left, a half-full amber vessel with 11:42 across the waterline, white above it and amber below, and Pause and Skip stacked at the right" width="720"> |

## Reproduce the captures

Run these from the repository root. `DEVICE_ID` is the simulator I used. On another machine, pick one from `xcrun simctl list devices available`.

```bash
DEVICE_ID=19E643F3-B20D-4E3F-8877-4FE065C4EAE1
BUNDLE_ID=Qi.VibePomodoro
PREVIEW_SUITE=Qi.VibePomodoro.DocsPreview
```

Build, boot and install the app. Skip `boot` if the simulator is already running.

```bash
xcodebuild \
  -project VibePomodoro.xcodeproj \
  -scheme VibePomodoro \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$DEVICE_ID" \
  -derivedDataPath /tmp/Pomori-docs-build \
  build CODE_SIGNING_ALLOWED=NO

xcrun simctl boot "$DEVICE_ID"
xcrun simctl bootstatus "$DEVICE_ID" -b
xcrun simctl install "$DEVICE_ID" \
  /tmp/Pomori-docs-build/Build/Products/Debug-iphonesimulator/VibePomodoro.app

xcrun simctl status_bar "$DEVICE_ID" override \
  --time '9:41' --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --batteryState charged --batteryLevel 100
```

Set the isolated defaults suite before `--reset-vibe-store`, because that flag clears whichever suite is selected. The helper below does that, closes the previous launch, and sets the appearance, language and notification fixture:

```bash
preview() {
  local appearance="$1"
  shift
  xcrun simctl terminate "$DEVICE_ID" "$BUNDLE_ID" 2>/dev/null || true
  SIMCTL_CHILD_VIBE_DEFAULTS_SUITE="$PREVIEW_SUITE" \
  SIMCTL_CHILD_VIBE_NOTIFICATION_PERMISSION=allowed \
  xcrun simctl launch "$DEVICE_ID" "$BUNDLE_ID" \
    --ui-testing --reset-vibe-store "--appearance-$appearance" \
    -AppleLanguages '(en)' -AppleLocale en_US "$@" || return
  sleep 10
}
```

Launch the paused Focus fixture and capture it. The helper waits ten seconds because shorter waits sometimes caught a blank launch frame or a half-finished appearance change. Check each image before replacing a screenshot, and wait longer if the page hasn't settled.

```bash
SIMCTL_CHILD_VIBE_FOCUS_FIXTURE=focus-2-0.5 preview light
xcrun simctl io "$DEVICE_ID" screenshot docs/screenshots/focus-light.png
```

Repeat with `dark` and the matching filename. Focus fixtures are written `<phase>-<round>-<progress>`, and a trailing `-running` leaves the timer running.

| Screenshot stem | Fixture or launch recipe |
| --- | --- |
| `focus` | `VIBE_FOCUS_FIXTURE=focus-2-0.5` |
| `short-break` | `VIBE_FOCUS_FIXTURE=shortBreak-1-0.5` |
| `long-break` | `VIBE_FOCUS_FIXTURE=longBreak-4-0.5` |
| `focus-finished` | Launch the Focus fixture, tap Finish early, confirm, and let the summary settle. |
| `focus-immersive-light` | Launch the light Focus fixture and tap the background outside the vessel. |
| `productivity` | `VIBE_PRODUCTIVITY_FIXTURE=long-extreme`, with `--open-productivity`. |
| `productivity-empty` | No fixture, with `--open-productivity`. |
| `productivity-detail-light` | Launch populated Week in light mode and scroll to Rhythm and Sessions. |
| `productivity-selected-light` | In that detail view, tap the last day, 18 November in this capture. |
| `productivity-month-light` | Open Time Range and choose Month, retaining the detail scroll position. |
| `productivity-year-light` | Open Time Range and choose Year, retaining the detail scroll position. |
| `settings` | No session or history fixture, with `--open-settings`. |
| `settings-picker` | `--open-settings --expand-focus-settings-picker`, which opens the Focus wheel at 25 minutes without a tap. |

With `simctl`, app environment variables need the `SIMCTL_CHILD_` prefix. For example, populated Productivity, empty Productivity and Settings:

```bash
SIMCTL_CHILD_VIBE_PRODUCTIVITY_FIXTURE=long-extreme \
  preview light --open-productivity
xcrun simctl io "$DEVICE_ID" screenshot docs/screenshots/productivity-light.png

preview light --open-productivity
xcrun simctl io "$DEVICE_ID" screenshot docs/screenshots/productivity-empty-light.png

preview light --open-settings
xcrun simctl io "$DEVICE_ID" screenshot docs/screenshots/settings-light.png
```

A fixture only applies to its own launch, so the next preview starts clean. For other permission states, change `allowed` in the helper to `denied` or `notDetermined`.

### Live Activity

The Live Activity only shows while the app is in the background, so these launches skip the helper and its wait:

```bash
SIMCTL_CHILD_VIBE_DEFAULTS_SUITE="$PREVIEW_SUITE" \
SIMCTL_CHILD_VIBE_NOTIFICATION_PERMISSION=allowed \
SIMCTL_CHILD_VIBE_FOCUS_FIXTURE=focus-2-0.5-running \
xcrun simctl launch --terminate-running-process "$DEVICE_ID" "$BUNDLE_ID" \
  --ui-testing --reset-vibe-store -AppleLanguages '(en)' -AppleLocale en_US
```

Then go to the home screen with Device > Home. After a few seconds the session shows in the compact island. Click and hold the island to expand it. Dragging down from the top-left edge opens Notification Center, which shows the Lock Screen card.

| Image | Fixture and steps | Crop `w:h:x:y` |
| --- | --- | --- |
| `live-activity-lock-screen` | `focus-2-0.5-running`, Home, Notification Center | `1170:406:18:1854` |
| `live-activity-lock-screen-complete` | `longBreak-4-0.5`, Home, expand, Skip, Notification Center | `1170:406:18:1854` |
| `live-activity-expanded` | `focus-2-0.5-running`, Home, open a folder, expand | `1170:446:18:18` |
| `live-activity-expanded-paused` | `shortBreak-1-0.5`, Home, open a folder, expand | `1170:446:18:18` |
| `live-activity-compact` | `focus-2-0.5-running`, Home | `603:158:323:18` |
| `live-activity-compact-complete` | `longBreak-4-0.5`, Home, expand, Skip | `485:158:359:18` |
| `live-activity-always-on` | `focus-2-0.5-running`, Device > Lock, with the app in front | `1138:402:34:1836` |
| `live-activity-lock-screen-light` | `focus-2-0.5-running` on a light wallpaper, Device > Lock, then Home | `1170:410:18:1853` |

Crop the full 1206 × 2622 capture with ffmpeg, for example:

```bash
ffmpeg -i lock-screen-full.png -vf "crop=1170:406:18:1854" \
  docs/screenshots/live-activity-lock-screen.png
```

These offsets fit this simulator with nothing else on the Lock Screen. If the card or the island sits elsewhere, measure it again.

StandBy needs a phone. Unlock it, launch the fixture with `devicectl`, then lock the phone, put it on its side on a charger, tap the Live Activity and take the screen. `PHONE_ID` comes from `xcrun devicectl list devices`.

```bash
xcrun devicectl device process launch --device "$PHONE_ID" --terminate-existing \
  --environment-variables '{"VIBE_DEFAULTS_SUITE":"Qi.VibePomodoro.DocsStandBy1","VIBE_UI_TESTING":"1","VIBE_FOCUS_FIXTURE":"focus-2-0.5-running","VIBE_NOTIFICATION_PERMISSION":"allowed"}' \
  "$BUNDLE_ID"
xcrun devicectl device capture screenshot --device "$PHONE_ID" \
  --destination docs/screenshots/live-activity-standby.png
```

I leave out `--reset-vibe-store` on a phone. A suite name that was never used is empty anyway, and if the suite didn't apply, the reset would clear the phone's own sessions. Opening the app normally afterwards ends the test card.

Afterwards, check the images, their size and the Markdown paths, then clear the status-bar override:

```bash
xcrun simctl status_bar "$DEVICE_ID" clear
```
