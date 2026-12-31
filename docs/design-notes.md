# Design notes

I want a timer I can start and leave beside me while I work. So the countdown is big, and the actions I need often all fit on one screen. The vessel also changes shape with each phase, so one glance tells me where I am.

These notes explain the decisions behind the app and what isn't done yet. Setup is in the [README](../README.md), and the [screenshot gallery](screenshots/README.md) has more states.

The app has three pages, Focus, Productivity and Settings, and everything stays on the device. On iPhone it only runs in portrait. In landscape the top of the vessel got cut off and the controls slid under the tab bar. A layout for a phone on a desk stand needs its own design, so I locked the orientation for now.

## The vessel

| Phase | Default | Shape | Color |
| --- | --- | --- | --- |
| Focus | 25 min | Upright drop, full low down and gathered toward the top | Amber Gold in light mode, Moonlight Gold in dark mode |
| Short Break | 5 min | Rising bubble, wider high up and gently leaning | Soft Mist |
| Long Break | 15 min | Broad, low vessel at rest | Soft Jade |

Focus is taller than it is wide, so it can't be mistaken for the long break. All three stand on the same baseline, and the liquid fills each one from its own bottom to its own top.

Making it look like glass came down to a lot of small things. An early outline bent sharply where its curves met and looked cut, so the outlines now curve smoothly all the way around. The wall has visible thickness, and the liquid meets it with no gaps. Light comes from the upper left and casts a soft shadow to the lower right. A caustic in that shadow brightens as the vessel fills. Seen slightly from above, the surface is an ellipse with two layers of waves. The liquid gets deeper in color where light travels further through it.

In dark mode the glass looked like acrylic. The whole top half was gray and the rim caught about the same amount of light all the way around. I kept the center clear. A narrow reflection curves around the upper left, and the lower right picks up the color of the liquid as it rises.

I tried three lighter shades of amber for Focus. Even the palest looked too yellow next to the two breaks. I settled on Moonlight Gold, a faint warm tint with most of the gold in the submerged digits and the light along the wall. Mist and jade kept their colors.

| Focus | Short break | Long break |
| :---: | :---: | :---: |
| <img src="screenshots/focus-dark.png" alt="Paused Focus vessel with pale gold liquid in dark mode" width="230"> | <img src="screenshots/short-break-dark.png" alt="Paused pale leaning short-break vessel, dark mode" width="230"> | <img src="screenshots/long-break-dark.png" alt="Paused broad jade long-break vessel, dark mode" width="230"> |

The countdown is set in Didot Bold. It sits inside the glass as a thin solid, with a lit bevel and a soft shadow on the back wall. Below the surface the liquid tints and bends it. At the waterline that bend is only a small kink, never a second digit.

The regular waves move slowly and stop on pause. The glass responds to every change in direction. While you drag and as it settles, the glass, the water and the light beneath it move together on each display refresh. If rendering falls behind, the next frame catches up to the motion without stretching the rebound. Once the glass and water settle, the running timer returns to 12 updates a second for the waves. When the phase changes, every layer of the vessel follows the same timing, so none of them reaches the new shape early. The vessel only fills completely during the last second, because looking full a few seconds early gives the wrong cue.

Drag the glass sideways and it leans a little, with its foot planted and the digits upright. A slow pull barely disturbs the liquid. Pull quickly to the right and the water rises along the left wall first. Stop and it washes up the right wall, then settles even if you keep holding the glass. When you let go, the glass springs back before the water comes to rest. This works before Start, while running and on pause, even with the controls hidden. Reduce Motion turns it off.

The light stays above and to the left as the glass leans. The reflection slides along the shoulder and the small patch of light beneath the glass shifts toward the deeper side of the liquid.

A short drag is silent and gives no haptic feedback. Pull farther and there's one soft tap. A quick release can give a lighter tap if enough time has passed since the first. Both follow Settings → Alerts → Haptics. Dragging never plays a sound.

### Finishing in place

When a session ends, the vessel stays where it is and becomes the summary. The countdown turns into the focus time I recorded. The fill settles to the share of planned focus I actually did, just below the rim if I hit the plan. A session ended early says Session finished, with a short note that the work was kept. Done drains the vessel back to its starting level and turns back into Start.

FOCUSED, above the total, uses Didot's small capitals. It replaced SF Expanded Heavy caps, which read as a second voice next to the numerals. It's printed flat, because the 3D side striped its thin strokes at that size.

I kept Back and Skip on the buttons. I rarely need them during a focus block, and brushing the glass while picking up the phone could cost me the whole round. Dragging the glass never changes the step, the time left or the session record.

Finish early already covers stopping sooner. If I add extensions later, I'd start with explicit buttons like +5 min.

## Controls

The main button sits under the vessel, with Back and Skip on either side and Reset and Finish early at the top. Buttons that aren't useful yet disappear but keep their place, so the main button never moves.

Pause stays neutral, so the vessel stays the strongest color while a step runs. Start, Resume and Done get a light wash of the phase color. In dark mode that wash turned khaki over the glass, so I kept a richer amber for the Focus buttons.

The status line adds Paused while a step is paused. Before that, a paused countdown and a running one looked the same at a glance. Tapping the background hides everything except the vessel. I don't dim the digits there, because numbers that stop changing are cue enough, and dimming would drop them below 3:1.

The labels on Focus grow with Dynamic Type up to the first accessibility size and then stop. The controls sit at fixed distances from the vessel, and anything bigger would run into it.

## Statistics

Every number on Productivity should be easy to explain. Only finished sessions count, and only time that actually ran. Paused time adds nothing, and a block only counts as completed if it ran its full length.

| Number | What it means |
| --- | --- |
| Focus Time | Time recorded in focus blocks |
| Breaks | Time recorded in short and long breaks |
| Sessions | Finished sessions that started in the selected window |
| Filled dots | Focus blocks that ran their full length in that session |
| Daily Focus Avg | Focus time divided by the days that had any focus |
| Streak | Days in a row with focus. It holds through today and ends only after a whole day without focus. |

A session that crosses midnight is split between the two days. Lifetime totals stay in hours, so they can't be mixed up with the streak's days. With no history, Daily Focus Avg shows a dash, because 0m looked like a real average.

The Rhythm chart covers the last 7 days, 30 days or 12 months. Month is 30 daily bars. Weeks don't divide 30 days evenly, and a short last group could look like a drop in activity. Week and Year keep faint empty columns behind the bars so missing days keep their place. Month leaves them out, because thirty of them read as stripes. Tapping a bar shows that slot's figures and sessions. It's tap-only, so dragging over the chart still scrolls the page.

The Rhythm legend has two columns, one for each color in the chart. They line up with Daily Focus Avg and Streak above. At the default text size, Rhythm ends just above the tab bar when the page opens. The chart keeps its height as the large title collapses, so Sessions scrolls with Rhythm at a constant distance.

Sessions lists the five most recent sessions in the selected window. The heading says “Latest 5 of 7” when seven match and stays plain when all the rows fit. Tapping a bar narrows the list to that day or month. The dots show which rounds finished in each session. A session that runs past midnight keeps all its dots on the day it started, even though the chart splits its time across days.

This page uses SF Pro with monospaced digits. Didot stays inside the vessel, because here it would add a second voice and crowd the numbers.

| Month | Selected day | Empty history |
| :---: | :---: | :---: |
| <img src="screenshots/productivity-month-light.png" alt="Thirty daily stacked bars in the rolling Month window" width="230"> | <img src="screenshots/productivity-selected-light.png" alt="Tuesday 29 December selected, with one matching session and other bars dimmed" width="230"> | <img src="screenshots/productivity-empty-light.png" alt="Light empty-history page with zero totals and no generated bars" width="230"> |

## Reminders

A phase ending and the next one starting count as one event and get a single response. Back and Reset have shorter sounds, and three notes mark the end of the session. Coming back from the background never replays the sounds I missed.

Under Settings → Alerts → Sound Style, choosing a sound plays the phase change once. Marimba is the default. Piano, Harp and Chime use the same cues, and Classic keeps the original whoosh, pop, reset tone and thud. The choice applies to pending notifications too.

The four new styles use CC0 recordings from the [Versilian Community Sample Library](https://github.com/sgossner/VCSL/tree/c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e). The samples come from Marimba, Grand Piano (Steinway B), Concert Harp and Hand Chimes. Each note was trimmed, tuned and faded before mixing the cues.

When the app isn't in front, a notification marks each change and says what ended and what comes next:

| Moment | Title | Body |
| --- | --- | --- |
| Focus ends, short break starts | Focus complete | Short break, 5 min. |
| Short break ends, focus starts | Break over | Focus round 2 of 4, 25 min. |
| Final focus ends, long break starts | Focus complete | That was the last round. Long break, 15 min. |
| Long break ends | Session complete | 1h 40m focused · 4 of 4 focus blocks |

While the app is open, only its own sound and haptic play, so nothing happens twice.

I mark the notifications Time Sensitive. If an iOS Focus like Work holds a reminder back, a break passes without me noticing. That needs an entitlement a free developer account can't get. I sign the app with a free one for now, and the release IPA doesn't include the entitlement, so iOS delivers them as ordinary notifications.

The app asks for notification permission on the first Start, since nothing needs a reminder before that.

## Live Activity

While a step runs or is paused, the session also shows on the Lock Screen and in the Dynamic Island. The card has the same vessel as Focus, in the phase's outline and color, next to the phase, the round and a Didot countdown. A paused step says Paused. The compact island only fits a small vessel and the countdown, so a pause there is just a countdown that stops. I tried a pause symbol next to it, but that's the symbol the Pause button shows while time is running, so next to a stopped countdown it said the opposite.

| Lock Screen | Dynamic Island, paused |
| :---: | :---: |
| <img src="screenshots/live-activity-lock-screen.png" alt="Lock Screen card for a running Focus step, with the amber vessel half full, 11:55 left, and Pause and Skip buttons" width="360"> | <img src="screenshots/live-activity-expanded-paused.png" alt="Expanded Dynamic Island for a paused short break, with Short Break over Paused, 2:30 left, and Resume and Skip buttons" width="360"> |

The card and the expanded island use the same sizes for the vessel, the text, the countdown and the buttons, so they look like one object. In the island, iOS keeps the text under the camera. The first version had a small vessel at the left edge and the middle looked empty, so I made the vessel as tall as the countdown and the buttons beside it.

A Live Activity can't run the shader, so the card's liquid has no waves, bending or glints. The countdown and the liquid still keep moving while the app is suspended, because iOS draws both from the step's start and end.

The buttons run in the app, which stays the only owner of the session. Before it applies a tap, it catches up on any step that ended while it was suspended.

| Button | What it does |
| --- | --- |
| Pause / Resume | Asks for the state the button shows, so a second tap before the card updates doesn't undo the first. |
| Skip | Skips the step that's running when the tap arrives, or the paused one. A tap within a second after a step changed by itself was meant for the step before, so the app ignores it. |

A tap plays no sound or haptic. At first each tap took about two seconds, because iOS started a separate helper process for every tap. On iOS 27 the buttons go straight to the app, and a tap reaches a suspended app in about 0.1 s. A paused card still goes through the helper. Once I've left the app, that card has ended or is about to, so a tap on it may have to start a new card, and from the background iOS only allows that through the helper.

While the app is suspended or quit, the card still moves through the session. A running session moves on by the clock, so the card draws the next steps ahead of time, stacked, and shows each only during its own step. At a step's end a system progress bar sweeps the next one in from left to right in 0.4 seconds. The first version only knew one step ahead and then sat at 0:00 until I opened the app.

iOS limits how much a card may draw to about 2 MB, and a card over that shows nothing at all, not even in the island. Text costs the most, so the steps share what repeats. Each phase's outline, name and buttons are drawn once, and only the liquid and the countdown once per step. A card carries four steps, or five when they're only focus blocks and short breaks. When the last of them ends, iOS draws the card once more, from that moment, and only once. Two drawings cover a default session of four rounds and its summary. The notification still marks every change.

A paused step has no end, so nothing would take its card away while the app is suspended, and iOS only removes a card after eight hours. So when a step is paused and the app isn't in front, the app ends the card itself. It waits as long as iOS lets it run in the background, two minutes at most, so the island keeps the paused card for a moment. Ending it the moment I left felt abrupt on the phone. After that the card stays on the Lock Screen until 15 minutes after I left.

If the session ends while I'm away, because the long break ran out or I skipped it from the card, the card stays and shows the summary. It reads like the one on Focus, with the focus blocks and the total under FOCUSED, and the vessel sits just below the rim if I hit the plan. The title is just Complete, because Session complete doesn't fit next to the vessel. In the compact island it sits next to a checkmark. Opening the app ends the card, because the summary is there. A session I finish in the app ends it right away. If I swipe the card away, it stays gone until the app restarts or a new session begins.

| Lock Screen | Compact island |
| :---: | :---: |
| <img src="screenshots/live-activity-lock-screen-complete.png" alt="Lock Screen card after the session ended, reading Complete, 4 of 4 focus blocks, and FOCUSED 1h 40m beside a nearly full jade vessel" width="360"> | <img src="screenshots/live-activity-compact-complete.png" alt="Compact Dynamic Island with the jade long-break vessel and a checkmark" width="149"> |

On the Always-On display the card keeps its layout and turns its light down. The liquid takes a deeper shade of the phase color, the glass and the round line dim, and the buttons look unavailable, which is what the HIG asks for there. iOS updates the countdown once a minute and shows the seconds as dashes. I tried counting down in whole minutes instead, but every format I found read "-12 min", spelled out "12 minutes", which doesn't fit, or got dashed too.

The dimmed display doesn't animate. iOS draws its frames ahead and shows each until the next, often a minute later. On my iPhone 14 Pro one of them caught a step switch halfway, and the card showed half Focus and half Short Break for a minute. In dim light the switch is now a jump that's over when the step ends.

On iOS 27 the card's look follows the wallpaper, not Light or Dark mode. On a light wallpaper the card is light, with the app's page color behind it and darker phase colors for the titles and buttons. iOS only updates a card's tint when the app sends something new, so after a wallpaper change the old tint would stay for the rest of the step. The card paints its own surface instead, and that follows the wallpaper right away.

| Always-On | Light wallpaper |
| :---: | :---: |
| <img src="screenshots/live-activity-always-on.png" alt="Always-On Lock Screen card for a running Focus step in round 2 of 4, with a deeper amber liquid, 12 and dashes for the seconds, and grayed-out Pause and Skip buttons" width="360"> | <img src="screenshots/live-activity-lock-screen-light.png" alt="Light Lock Screen card on a light wallpaper for a running Focus step in round 2 of 4, with 11:54 left and Pause and Skip buttons" width="360"> |

In StandBy, with the phone on its side at a charger, iOS shows the card full screen at twice the size. There it lays itself out like the Focus page turned sideways. The phase and the round sit at the left, the vessel in the middle with the countdown at the waterline, white above the surface and in the phase color below it, and the buttons stack at the right, all on StandBy's own black. The broad long-break outline sits low in its frame, so each outline is lifted until its middle meets the digits. The title is a size smaller than on the card, because Long Break crowded the glass. StandBy moves through the steps the same way as the card.

| StandBy |
| :---: |
| <img src="screenshots/live-activity-standby.png" alt="StandBy on an iPhone 14 Pro, with Focus and Round 2 of 4 at the left, a half-full amber vessel with 11:42 across the waterline, white above it and amber below, and Pause and Skip stacked at the right" width="720"> |

## Settings

All four rhythm settings use the same inline wheel, so choosing rounds works like choosing minutes. Rhythm changes apply from the next session, and everything else applies right away. Keep Screen On only holds while the timer runs, and its label says exactly that.

The switches are neutral gray. Amber already marks focus on this page, and four amber switches were the brightest thing on it. In light mode the gray also shows "on" more clearly than amber did.

Clearing the history removes finished sessions and statistics but keeps the current session and the settings.

## Look and feel

The vessel gives the app its identity, and I don't want anything competing with it. Navigation stays native, movement stays slow, and there are no rewards, check-ins, particles or constant wobbling.

Liquid Glass is only for controls that sit above content, like the tab bar, menus and the Focus buttons. Cards on Productivity and Settings use regular material, because their text needs a steady background.

The app icon uses the same three outlines. Nested, they read as a target or an eye, and arranged around the Focus shape they looked like an egg. Separate shapes rising at different heights read clearly as bubbles. Each is about 60% full, so the waterlines keep the icon recognizable even without color.

## What isn't done yet

- Instruments once flagged two main-thread microhangs (338 ms and 250 ms) around one Resume on my iPhone 14 Pro. Neither recurred in 25 automated cycles with the glass at rest or 12 more while it sprang back. The first Resume at rest had a shorter hitch (46 ms). The tests called the button action directly, so the original tap is still unexplained.
- On my iPhone 14 Pro I've measured rapid taps and the first automatic switch to a short break in dark mode. I haven't measured heat or battery over a long session. I've listened to the sound styles on it, but I haven't checked sound and haptics after a call or a Bluetooth switch, or whether lock-screen notifications play the chosen style. Performance with a long history isn't measured either.
- SwiftData and iCloud sync aren't there yet. I want the time accounting and storage settled first, and the migration has to keep the accounting, deduplication and history clearing intact. iCloud would only cover finished sessions and some settings, never a running timer.
- Send Feedback and Share App are placeholders that say Soon.
- On the Live Activity, a paused card's buttons take about two seconds, and the summary card stays until I open the app, because ending it without the app would need a push from a server. A session of more than four rounds that the app never sees stops at 0:00 before its end, since two drawings don't reach that far. The first tap after a step switched by itself lights up a layer I can't see, so the button seems not to react, although the tap works.
- The native macOS experiment is shelved.
- Imported sounds, advanced analytics and more elaborate reminder rules aren't implemented.
- An interface built around animated numerals is still just an idea. The vessels stay until I pick a different direction.
