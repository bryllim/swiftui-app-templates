# Klang

A strength workout logger and rest timer for iPhone, built around one object: a machined steel weight that heats up as you train and cools while you rest. SwiftUI, Swift 6, iOS 17, no dependencies.

| Today | Today, light | Lifting |
| --- | --- | --- |
| ![The week as a ring gauge of steel with a glowing channel, above the lifts of the next session](Docs/home-dark.png) | ![The same screen on aluminium](Docs/home-light.png) | ![A live set: weight and reps as two large wheels under an arc of hot steel](Docs/live.png) |

| Resting | Progress | Nothing yet |
| --- | --- | --- |
| ![The ring drawn in around the time left, still glowing](Docs/rest.png) | ![Estimated max drawn on fine graph paper](Docs/progress.png) | ![A cold steel weight and one button](Docs/empty.png) |

- **Today** shows the weight you moved in the last seven days as a gauge, and the next session as a list you read under one lit line. An unfinished session takes its place until you pick it up or throw it away.
- **Lifting** is two wheels, weight and reps. The arc above heats with the effort the numbers ask for, and one line says how they compare with last time and which plates go on each side.
- **Resting** draws the same arc in to a whole ring. It is struck nearly white when you log a set and cools to bare steel as the rest runs out.
- **Finishing** is a slide, so a phone on the floor cannot do it. The weight heats on the way across, then cools beside the total.
- **Log** is a timeline. Each session has a length to scale with the biggest one, with a hot end if it broke a record. Swipe to delete, with undo. Each session opens to a trace of every set in the order it was lifted.
- **Progress** draws estimated one-rep max on graph paper, or volume as bars. Drag to read any session. Records are engraved on a plate underneath.
- **The session editor** sets lifts, sets, reps, rest and first weight, with drag to reorder and your own exercises.

## The character

Klang's mascot is a machined steel weight. It has no face: it speaks through heat, how far it leans and the light in its core. Drag it and it tips towards your finger. Every empty and error screen shows it. Its moods are in `MassState`, drawn by `MassView.swift`.

| Mood | When |
| --- | --- |
| `cold` | Nothing logged yet: bare steel, facing you |
| `warming` | Between the two, as it heats along the slide that finishes a session |
| `hot` | Every set is done, or the session is finished: the core is nearly white |
| `resting` | After effort: dull from the outside in, lying back |
| `cracked` | Something broke: it leans, and light gets out through the split |

## Requirements

- Xcode with Swift 6. Built and tested with Xcode 27.3.
- iOS 17.0 or later, iPhone, portrait.
- No third-party packages, no networking, no bundled fonts, no SF Symbols, no Swift Charts, no Metal.

## Quickstart

1. Open `Klang.xcodeproj`, choose the `Klang` scheme and an iPhone simulator, and run.
2. The first launch seeds 22 weeks of training so there is something to look at. To ship with an empty log, change `AppContext.live` in `App/KlangApp.swift` so the seed closure returns `WorkoutData()`.
3. To run on a device, set your team and change the bundle identifier in `project.yml` or in Xcode.

The project file is generated from `project.yml` by [XcodeGen](https://github.com/yonaskolb/XcodeGen) and committed, so you only need XcodeGen if you change `project.yml` or prefer it for adding files.

## How it is built

MVVM with one direction of flow. Views render state and send intents. View models are `@MainActor @Observable`, own a `LoadState`, and never import SwiftUI. They reach the outside world only through `AppContext`: a repository, the screen-awake switch, rest alerts, a calendar and a clock. Tests replace all five.

Rules about lifting live in `Models` as plain functions with no storage and no clock, which is why they can be tested directly.

### Load states

Every view model that loads data goes through the same machine.

```mermaid
stateDiagram-v2
    [*] --> loading
    loading --> loaded: data found
    loading --> empty: nothing there yet
    loading --> failed: could not be read
    failed --> loading: Try again
    failed --> empty: Start a new log, if the file is damaged
    empty --> loaded: something was added
    loaded --> loaded: data changed, reloaded in place
    loaded --> empty: last item deleted
    loaded --> failed: reload failed
```

`failed` covers three cases. A damaged file can never be read, so Today, Log and Progress also offer a new log, after asking once. The damaged file stays beside the new one as `workouts-unreadable-<time>.json`. A file the phone wouldn't hand over, or one saved by a newer Klang, is never moved, and the new log isn't offered.

A reload keeps the current content on screen. Only a first load or a retry shows the skeleton. Settings is `empty` until a set has been logged: it says so, and its controls still work, because defaults always exist.

### A session

```mermaid
stateDiagram-v2
    [*] --> Today
    Today --> Lifting: Start
    Lifting --> Resting: Log set
    Resting --> Lifting: time is up, or Skip rest
    Resting --> Lifting: Undo set
    Lifting --> Complete: last planned set
    Complete --> Lifting: One more set
    Complete --> Logged: Slide to finish
    Lifting --> Logged: Finish early
    Lifting --> Today: Leave, or throw it away
    Today --> Lifting: Pick it up
    Logged --> Today: Done
```

### Things worth knowing

- **Timers are two dates.** `RestTimer` stores when rest started and when it ends. Nothing counts down, so it is right after backgrounding, a relaunch or an hour locked. A sleeping task wakes the view model at the end, but the dates decide whether rest is over.
- **The session is saved on every change**, in order. A session touched in the last three hours reopens by itself at launch. An older one waits on Today.
- **Forgotten sessions** end five minutes after their last set if you finish them more than 45 minutes later.
- **Weights keep the unit they were lifted in**, in hundredths. 225 lb stays 225 lb. Values are converted only to be shown or compared, and lifts within 0.05 kg count as the same.
- **Steps** follow the equipment: 2.5 kg or 5 lb on a bar, 2 kg or 5 lb for dumbbells, 4 kg or 5 lb for kettlebells, 5 kg or 10 lb on machines. A bar never goes below its own weight.
- **Estimated one-rep max** is Epley, `weight × (1 + reps / 30)`. A single counts as exactly what was lifted. Sets over 12 reps give no estimate.
- **Records** are worked out by replaying the log, not stored, so deleting a session puts its records back where they belong. The first session of a lift is a baseline and ties do not count. Rep records only apply to sets with no added weight.
- **The gauge on Today** covers the last seven days, not a calendar week, so it does not fall to nothing every Monday. Its scale comes from your average over the four weeks before.
- **Deleting is immediate** and undo stays up for six seconds, or thirty with VoiceOver on.
- **The screen stays awake** while a session is open.

## Folders

```
Klang/
  App/                   Entry point, root view, debug launch options
  Models/                Weights, plates, sessions, timers, records, week load, chart scales
  ViewModels/            One per screen, plus AppModel for navigation
  Views/Screens/         Today, live session, done, log, session detail, progress, editor, settings
  Views/Components/      Sheet, tab bar, wheels, live ring, slide, swipe to delete, chart, engraved plate
  DesignSystem/          Palette, heat, type, motion, icons, SVG path parser
  DesignSystem/Steel/    The light, the lathe, the ring and the weight
  Services/              Repository protocol, file store, mock store, seed data, device services
  Resources/             App icon, launch colour
KlangTests/
```

## Retheme it

**Colour.** `DesignSystem/Palette.swift` holds two palettes, `graphite` (dark) and `aluminium` (light): one ink on one ground, and a surface one step off it. Views read `@Environment(\.palette)`, which follows the colour scheme. The tests fail if text contrast drops below 4.5 to 1. If you change `ground`, change `LaunchGround` in the asset catalog to match.

**Heat.** The only hue in the app is the ramp in `DesignSystem/Heat.swift`, from a dull ember to nearly white. Change its seven stops and the ring, the weight, the numerals, the chart and the slide all follow. Keep each stop brighter than the one before it, since brightness is what carries the reading. A test checks this.

**Metal.** Nothing is an image. `Studio` describes the room: a softbox, a strip light opposite and how strong they are. `Lathe` turns a profile into shaded rings, `Ring` draws the gauge, and `Mass` draws the weight. Change the light in `Studio` and every piece of metal is relit.

**The weight.** `MassPose` is seven numbers (heat, soak, skin, two of lean, crack and light), so SwiftUI can animate between any two. Its states are in `MassState`: `cold`, `warming`, `hot`, `resting` and `cracked`. See them all with `-screen mass`.

**Type.** `DesignSystem/Typography.swift` lists every named style. All of it is the system face, expanded for numerals and titles. To use another font, change `TypeStyle.font`. The wheels are laid out from the size of a digit, so check them at 375 points if yours is wider.

**Icons.** `DesignSystem/Icon.swift` has 12 icons on a 24 by 24 grid as SVG path data. Paste the `d` attribute of any 24 by 24 outline icon into a new case. The parser supports every path command, including arcs.

**App icon.** `IconArt` at the end of `Views/Components/MassView.swift` draws it with the same code as the app. Change it there, look at its preview, and export it at 1024 by 1024 into the asset catalog.

**Motion.** `DesignSystem/Motion.swift` names each animation by purpose: `move`, `press`, `settle`, `swap`, `warm` and `cool`.

## Swap the data layer

Everything goes through the `WorkoutRepository` protocol in `Services/WorkoutRepository.swift`. The shipped `FileWorkoutRepository` is an actor that keeps one JSON file in Application Support and writes it atomically. If that file cannot be read, it reports an error and leaves the file alone. It never replaces it with an empty log by itself. `startOver()` renames a damaged file and begins an empty log without the seed data.

To use SwiftData, HealthKit or a server, write another type that conforms to the protocol and pass it in `AppContext.live`. No view model changes.

`MockWorkoutRepository` keeps everything in memory and can be told to be `slow`, `stalled` or `failing`. Previews and tests use it.

## Launch arguments

Debug builds only. Set them in the scheme, or with `xcrun simctl launch <device> com.bryllim.templates.klang -screen log -state empty`.

| Argument | Values |
| --- | --- |
| `-screen` | `start` `live` `rest` `record` `complete` `done` `log` `detail` `progress` `routine` `settings` `order` `finish` `mass` |
| `-state` | `populated` `empty` `loading` `error` |
| `-appearance` | `light` `dark` |
| `-unit` | `kg` `lb` |
| `-rest` | Seconds left on a three-minute rest, with `-screen rest` |
| `-canvas` | `375x740`, or any size, to squeeze the app into a smaller phone |

`-screen`, `-state` and `-unit` switch to an in-memory copy of the seed data, so nothing you do there touches the real log. `error` stays until you choose Start a new log.

## Accessibility

- Every control has a VoiceOver label. The wheels, the steppers, the charts and the sheet handle are adjustable, so nothing depends on dragging. Reordering has Move up and Move down actions, a session in the log has a Delete action, and the slide is a plain button.
- The chart has an audio graph. The end of a rest is announced.
- Sheets close with the VoiceOver escape gesture, unless there are unsaved changes, in which case they say so.
- Text follows Dynamic Type to the largest size. Numerals are already very large, so they stop growing earlier, and the live session stops at the first accessibility size to keep its wheels on screen.
- With Reduce Motion on, nothing travels. Screens and numbers cross-fade, and the flash round the ring is left out.
- Heat never carries meaning alone. Whatever glows also has a number, a length or a word.

## Tests

Swift Testing, in `KlangTests`. Run them with Cmd-U. They cover every load state and retry, the file store across relaunches, starting over without losing a damaged file, the full flow from building a session to deleting it from the log, undo and its failures, plate maths for every weight the wheel can reach in both units, one-rep max, records, timers, months and days off across daylight saving, chart scales, contrast, the heat ramp and the SVG parser.

## Credits
**Developed by Bryl Lim**

Bryl is a full-stack engineer who builds modern web and mobile apps, currently focused on generative AI. He loves turning rough ideas into things people actually use.

[Website](https://bryllim.com) · [GitHub](https://github.com/bryllim) · [LinkedIn](https://linkedin.com/in/bryllim) · [X](https://x.com/bryllim_) · [Instagram](https://instagram.com/bryl.lim)
