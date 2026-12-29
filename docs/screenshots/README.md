# Screenshot gallery

I took the 21 app screenshots on an iPhone 18 Pro simulator running iOS 27.2. I updated the four dark vessel screenshots on 28 December 2026. They show the new glass and the lighter Focus liquid in version 1.1.0. The nine [Live Activity](#live-activity) images come from the same simulator on 5 and 7 December 2026 and are cropped, except StandBy, which is a full screenshot from my iPhone 14 Pro. The sessions and history in them are generated test data. The [README](../../README.md) and the [design notes](../design-notes.md) each use a few of them.

## Capture environment

| Detail | Value |
| --- | --- |
| Original app captures | `b2b141e1472d`, 18 November 2026 |
| Productivity refresh | 29 December 2026, using an isolated simulator build |
| Build | Debug, `VibePomodoro` iOS scheme |
| Toolchain | Xcode 27.3 (27C47) for Productivity and the four updated dark vessels, Xcode 27.2 (27B52) for the original captures |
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
| Focus · 12:30 left in round 2 | <img src="focus-light.png" alt="Paused amber Focus vessel, light mode" width="230"> | <img src="focus-dark.png" alt="Paused Focus vessel with pale gold liquid in dark mode" width="230"> |
| Short Break · 02:30 left after round 1 | <img src="short-break-light.png" alt="Paused pale leaning short-break vessel, light mode" width="230"> | <img src="short-break-dark.png" alt="Leaning short-break vessel with mist blue liquid and a curved reflection in dark mode" width="230"> |
| Long Break · 07:30 left after round 4 | <img src="long-break-light.png" alt="Paused broad jade long-break vessel, light mode" width="230"> | <img src="long-break-dark.png" alt="Broad long-break vessel with jade reflected in its lower wall in dark mode" width="230"> |

### Finishing and immersion

| Finished early · Light | Finished early · Dark | Immersive · Light |
| :---: | :---: | :---: |
| <img src="focus-finished-light.png" alt="Light early-completion summary inside the amber vessel" width="230"> | <img src="focus-finished-dark.png" alt="Dark early-completion summary showing 37m above pale gold liquid" width="230"> | <img src="focus-immersive-light.png" alt="Light Focus vessel with controls, status bar, and tab bar hidden" width="230"> |

The completion images come from tapping Finish early in the Focus fixture above. That session has 37 minutes 30 seconds of focus, 5 minutes of breaks and one completed block, so the vessel reads 37m. VoiceOver reads the exact duration.

The immersive image is the same fixture after tapping the background, which hides the controls, status bar and tab bar.

## Productivity

The populated previews use the `long-extreme` UI-testing fixture, which generates 30 recent daily sessions and 11 older monthly ones. It's stress-test data, so some durations go past what the picker allows.

| Populated · Light | Populated · Dark | Rhythm and sessions · Light |
| :---: | :---: | :---: |
| <img src="productivity-light.png" alt="Light all-time summary and Week chart with generated history" width="230"> | <img src="productivity-dark.png" alt="Dark all-time summary and Week chart with generated history" width="230"> | <img src="productivity-detail-light.png" alt="Week chart with focus and break times above a list of five of the seven sessions" width="230"> |

The overview images start at the top of the page. In the detail image, “Latest 5 of 7” explains why only five of the week's seven sessions are visible.

### Ranges and selection

| Month | Year | Selected day |
| :---: | :---: | :---: |
| <img src="productivity-month-light.png" alt="Thirty daily stacked bars in the rolling Month window" width="230"> | <img src="productivity-year-light.png" alt="Twelve monthly stacked bars in the rolling Year window" width="230"> | <img src="productivity-selected-light.png" alt="Tuesday 29 December selected, showing one session and one completed block" width="230"> |

The Month and Year views show the five latest sessions in each window. Selecting 29 December in Week leaves a single row, so the “Latest” label disappears.

### Empty history

| Light | Dark |
| :---: | :---: |
| <img src="productivity-empty-light.png" alt="Light empty-history page with zero totals and no generated bars" width="230"> | <img src="productivity-empty-dark.png" alt="Dark empty-history page with zero totals and no Sessions card" width="230"> |

These launches reset the preview suite and load no history, so every total is zero and Daily Focus Avg shows a dash. A single line between the cards reads “No finished sessions yet.”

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

Pick a simulator from `xcrun simctl list devices available` and set `DEVICE_ID` to its UUID. From the repository root, prepare it and launch a fixture in the isolated preview suite. The script always sets that suite before `--reset-vibe-store`, because the flag clears whichever suite is selected. Without a suite it would clear the app's own data, so I don't launch with the flag by hand.

```bash
scripts/simulator-preview "$DEVICE_ID" prepare
SIMCTL_CHILD_VIBE_FOCUS_FIXTURE=focus-2-0.5 scripts/simulator-preview "$DEVICE_ID" launch light
```

Wait for the appearance and liquid to settle before capturing. I usually waited ten seconds. For a dark capture, use `launch dark`. Focus fixtures are written `<phase>-<round>-<progress>`, and a trailing `-running` leaves the timer running. A fixture only applies to its own launch, so the next preview starts clean.

```bash
xcrun simctl io "$DEVICE_ID" screenshot docs/screenshots/focus-light.png
```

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
| `productivity-selected-light` | In that detail view, tap the last day, 29 December in this capture. |
| `productivity-month-light` | Open Time Range and choose Month, retaining the detail scroll position. |
| `productivity-year-light` | Open Time Range and choose Year, retaining the detail scroll position. |
| `settings` | No session or history fixture, with `--open-settings`. |
| `settings-picker` | `--open-settings --expand-focus-settings-picker`, which opens the Focus wheel at 25 minutes without a tap. |

Use the `SIMCTL_CHILD_` prefix for the fixture environment variables in the table. For example, an empty Productivity preview uses `scripts/simulator-preview "$DEVICE_ID" launch light --open-productivity`. Set `SIMCTL_CHILD_VIBE_NOTIFICATION_PERMISSION` to `denied` or `notDetermined` to capture those Settings states.

### Live Activity

```bash
SIMCTL_CHILD_VIBE_FOCUS_FIXTURE=focus-2-0.5-running scripts/simulator-preview "$DEVICE_ID" launch system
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
  Qi.VibePomodoro
xcrun devicectl device capture screenshot --device "$PHONE_ID" \
  --destination docs/screenshots/live-activity-standby.png
```

I leave out `--reset-vibe-store` on a phone. A suite name that was never used is empty anyway, and if the suite didn't apply, the reset would clear the phone's own sessions. Opening the app normally afterwards ends the test card.

Afterwards, check the images, their size and the Markdown paths, then clear the status-bar override:

```bash
scripts/simulator-preview "$DEVICE_ID" clear
```
