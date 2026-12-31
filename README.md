# Pomori

Pomori is an iOS Pomodoro timer I'm building in SwiftUI. The timer is a glass vessel that fills up as time passes. In version 1.3.0 you can drag it sideways and watch the liquid slosh. A Live Activity puts the same vessel and countdown on the Lock Screen and in the Dynamic Island. The latest IPA is available for [sideloading](#install).

AI agents wrote the code. I do the UI design and the review, and many of the ideas are mine. I read up on SwiftUI along the way. The [design notes](docs/design-notes.md) explain the decisions behind it.

## Screenshots

| Focus | Productivity | Settings |
| :---: | :---: | :---: |
| <img src="docs/screenshots/focus-light.png" alt="Light Focus page with a paused 12:30 countdown in an amber glass vessel" width="250"> | <img src="docs/screenshots/productivity-light.png" alt="Light Productivity page with aligned all-time metrics and a two-column legend above the Rhythm chart" width="250"> | <img src="docs/screenshots/settings-light.png" alt="Light Settings page with session rhythm and alert preferences" width="250"> |
| <img src="docs/screenshots/focus-dark.png" alt="Dark Focus page with a paused 12:30 countdown in pale gold liquid" width="250"> | <img src="docs/screenshots/productivity-dark.png" alt="Dark Productivity page with the same focus and break totals for the last seven days" width="250"> | <img src="docs/screenshots/settings-dark.png" alt="Dark Settings page with the same preferences" width="250"> |

| Lock Screen | Dynamic Island |
| :---: | :---: |
| <img src="docs/screenshots/live-activity-lock-screen.png" alt="Lock Screen card for a running Focus step in round 2 of 4, with 11:55 left and Pause and Skip buttons" width="360"> | <img src="docs/screenshots/live-activity-expanded-paused.png" alt="Expanded Dynamic Island for a paused short break, with 2:30 left and Resume and Skip buttons" width="360"> |

Simulator captures on an iPhone 18 Pro with iOS 27.2. The Live Activity images are cropped to the card and the island. The charts show generated test data. More states and the capture commands are in the [full gallery](docs/screenshots/README.md).

## What I focused on

A progress ring would have been simpler, but I wanted the timer to feel like an object on the page. The vessel is where most of my time went. The first version looked nothing like glass. It looked fake. It took a lot of back-and-forth with the agents, plus reference images I dug up, to get it to where it is now.

Each phase has its own shape, and all three stand on the same baseline so the vessel doesn't jump when the phase changes.

| Short break | Long break | Finished early |
| :---: | :---: | :---: |
| <img src="docs/screenshots/short-break-light.png" alt="Short-break vessel with 02:30 remaining" width="250"> | <img src="docs/screenshots/long-break-light.png" alt="Long-break vessel with 07:30 remaining" width="250"> | <img src="docs/screenshots/focus-finished-light.png" alt="Early-completion summary with recorded focus time and a Done button" width="250"> |

The digits sit inside the glass, and a Metal shader lets the liquid tint and bend the part below the surface. When a session ends, the countdown turns into the focus total in the same vessel.

I also wanted the statistics to be easy to explain. If I skip a focus block after five minutes, those five minutes count, but the block doesn't. Paused time doesn't count at all. The summary leads with focus time instead of total time, so long breaks can't pad the number.

## Install

Pomori isn't on the App Store. The [latest release](https://github.com/FuzzyLion/Pomori/releases/latest) has an unsigned IPA for iOS 26.2 and later, with the sideloading steps in its notes. Use a tool that signs the app extension too, and keep the extension if it asks, because the Live Activity needs it.

## Run locally

Built with Xcode 27.3 (27C47) for iOS 26.2 and later, with no package dependencies. The Xcode project still uses the repo's old name, VibePomodoro.

1. Open `VibePomodoro.xcodeproj` in Xcode.
2. Select the `VibePomodoro` scheme and an iPhone simulator running iOS 26.2 or later.
3. Build and run. For a physical device, select your own signing team first.

The shader needs Xcode's Metal Toolchain. If it's missing, run:

```bash
xcodebuild -downloadComponent MetalToolchain
```

To build from the command line:

```bash
xcodebuild \
  -project VibePomodoro.xcodeproj \
  -scheme VibePomodoro \
  -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  build CODE_SIGNING_ALLOWED=NO
```

To run the unit and UI tests:

```bash
xcodebuild \
  -project VibePomodoro.xcodeproj \
  -scheme VibePomodoro \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.2' \
  test CODE_SIGNING_ALLOWED=NO
```

Change the destination if you don't have that simulator. The tests cover the session rules, statistics, persistence, reminders, the Live Activity and the main screens.

## How it works

One `PomodoroStore` holds the state, and the engine decides what comes next. Screens only display state and send actions. The timer doesn't count seconds itself. It works out the time left from `targetEndDate`, so it stays right when the phone locks or the app restarts.

```text
VibePomodoro/
├── VibePomodoroApp.swift       Creates the single store
├── ContentView.swift          Shared shell and tab navigation
├── AppIcon.icon/              Icon Composer source
├── Core/
│   ├── Engine/                Session construction and transitions
│   ├── LiveActivity/          Live Activity content, updates, controls
│   ├── Models/                Settings, snapshots, archives, aggregates
│   └── Store/                 Runtime, persistence, notifications, feedback
├── Screens/
│   ├── Focus/                 Vessels, shaders, controls, summary
│   ├── Productivity/          Summary, chart, session list
│   └── Settings/              Rhythm wheels and preferences
└── Shared/                    Reused theme and shell components
VibePomodoroLiveActivity/      Widget extension: Lock Screen and Dynamic Island
VibePomodoroLiveActivityShared/ Activity attributes and control intents
```

The Live Activity extension only draws what the store sends. Its countdown is the system's timer text and its liquid a system progress bar masked to the vessel outline, so iOS keeps both moving while the app is suspended. The store also sends the steps ahead, and the card stacks them as layers that more progress bars switch at each step's end, so it follows the session without the app. The buttons on the card run in the app. On iOS 27 they are plain app intents limited to the app with `allowedExecutionTargets`. iOS 26 keeps Live Activity intents, and so does a paused card, because a tap on it may have to start a new card from the background.

Data lives in UserDefaults for now. Settings, the active session, the history and the statistics cache are written separately, so changing a setting never rewrites the history.

The regular waves run at up to 12 frames a second while the timer runs on screen. Dragging the glass sideways makes it lean and the liquid slosh. The animation settles on its own and leaves the timer alone. I haven't measured heat or battery use on a real iPhone yet. Reduce Motion turns the movement off, and Low Power Mode drops the caustic light. The app also adapts to larger text, Increase Contrast and VoiceOver.

## License

The code is under the [MIT License](LICENSE). The name Pomori and the app icon in `VibePomodoro/AppIcon.icon/` aren't, so please don't publish a copy of the app under that name or with that icon.
