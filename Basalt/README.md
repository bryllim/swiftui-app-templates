# Basalt

A focus timer for iPhone. A black stone lies in raked sand, and each minute you focus draws one more ring around it. When the time is up the stone goes into your garden, where every day is a stretch of the same sand.

SwiftUI, Swift 6, iOS 17 and later. No packages, no network, no SF Symbols, no image files apart from the icon. UIKit is used in two places SwiftUI doesn't cover: haptics (`Haptics.swift`), and on iOS 18 and later a pan gesture that leaves vertical swipes to the page (`SidewaysDrag.swift`). On iOS 17 that gesture falls back to a SwiftUI drag.

| Setting a length | A session running | In the light appearance |
| --- | --- | --- |
| ![A black stone in dark sand with twenty-five rings](Docs/home-dark.png) | ![Moonlight on the ring being drawn](Docs/running.png) | ![The same screen on pale ash](Docs/home-light.png) |

| The garden | Patterns | One session |
| --- | --- | --- |
| ![Days of stones on one strip of sand](Docs/garden.png) | ![The hours of the day as raked ridges](Docs/patterns.png) | ![A session's stone in a tray, with its length and note](Docs/session.png) |

## What it does

- **Home** has the stone and the time. Drag round the stone to set the length; one full turn is 30 minutes, up to 90. Press Start and the rings smooth over, then come back one a minute with moonlight on the groove being cut. Tap the stone to pause, hold it to end early.
- **When time is up** the light passes once over the whole pattern. You can add a note, take the break, or stop there. Every fourth full session of the day is followed by a longer break.
- **The garden** is every day as one strip of sand, today at the bottom. Stones are sized by time and have one ring for every five minutes. A dry stone was ended early. Tap one to read it, correct its length or project, add a note, or delete it. Changes can be undone. The garden can be narrowed to one project.
- **Patterns** shows which hours you focus in, over the last four weeks. The sand rises where more minutes were given. Slide along it to read an hour.
- **Projects** each have a stone of their own shape and, if you like, a daily aim. Archiving one leaves its stones in the garden.
- **Settings** cover the lengths, when the long break comes, a daily aim, sound and haptic at the end, an optional notification, and the appearance.

## The character

Basalt's mascot is the stone. It has no face: it shows how it is by how wet it is and where light falls on it. It appears on every empty and error screen, at the end of every session, and on the icon. Its moods are in `StoneMood.swift` and are painted by `StonePainter.swift`.

| Mood | When |
| --- | --- |
| `settled` | Nothing yet, or a session ended early: dry and matt |
| `awake` | A length is being chosen, and on every full session in the garden: damp, with a clear highlight |
| `working` | A session is running: wet, with a lit edge that goes round once a minute |
| `resting` | Paused, or on a break: drying in low light |
| `finished` | A session is done: the whole rim is lit |
| `cracked` | Something could not be opened: a hairline split with light in it |

## Quickstart

1. Open `Basalt.xcodeproj` in Xcode with an iOS 17 or later simulator.
2. Run the `Basalt` scheme. The first launch has five sample projects, an archived one, and six weeks of sessions.
3. To run on a phone, choose your team under Signing & Capabilities and change the bundle id.

`project.yml` is the source of the Xcode project. If you add or move files outside Xcode, run `xcodegen generate`. You don't need XcodeGen just to open and build.

To ship without the samples, change the seed in `AppEnvironment.live()` to `Garden()`.

## How it is built

Five rules explain most of the code.

**Nothing counts seconds.** `Running` stores when a session began, when it was paused, and how long earlier pauses took. How far it has got is worked out from the clock each time someone asks. So it is right after the app was closed, the phone was off, or the clock was changed.

**A session belongs to the day it began on.** `Day` is a whole number of days with no time zone, and `Ledger` turns sessions into days. Every rule about streaks, long breaks and hours is there.

**A change is an edit, not a save.** The repository takes a closure and applies it to the latest stored garden, so two screens can't undo each other's work.

**View models hold state; views draw it.** Each is `@MainActor @Observable`, owns one `LoadState`, takes its repository and clock through its initialiser, and doesn't import SwiftUI. Models are `Codable` and `Sendable` values.

**The sand is a picture.** The `Relief` target works out the height of every grain, sweeps one shadow across it and develops the result into an image, away from the main thread. Everything that moves is a mask over pictures that are already there: a ring being cut, the light passing, the sand settling. At rest the app draws nothing.

```mermaid
stateDiagram-v2
    [*] --> Setting
    Setting --> Working: Start
    Working --> Paused: tap the stone
    Paused --> Working: tap again
    Working --> Finished: time is up
    Working --> Finished: ended after a minute or more
    Paused --> Finished: ended after a minute or more
    Working --> Setting: ended within the first minute
    Finished --> Resting: take the break
    Finished --> Setting: Done
    Resting --> Setting: the break is over, or ended
```

Every screen and sheet has the same four states:

```mermaid
stateDiagram-v2
    [*] --> loading
    loading --> loaded: the garden has something to show
    loading --> empty: it has nothing yet
    loading --> failed: it can't be read
    failed --> loading: Try again
    failed --> empty: a damaged garden is left behind
    empty --> loaded: a project or session is added
    loaded --> loaded: something in the garden changed
    loaded --> empty: the last one is deleted
```

A failed save does not leave `loaded`. The screen keeps what it had and one line says so.

**A damaged file.** If the garden is there but can't be read, trying again won't help, so the error also offers "Start a new garden". After asking once it renames the file, never deletes it, and begins an empty garden beside it. A file that opens, one the phone won't hand over at that moment, and one saved by a newer version are all refused.

**Loading.** A screen that is loading is drawn by the same views that draw it once it has loaded. They are given stand-in content and `isOutlined` in the environment, and draw hollows in the sand where words and controls will be. So every mark is in the right place at every text size. Nothing appears for the first 0.3 seconds, one band of light crosses every five seconds, and with Reduce Motion on it stays still. VoiceOver says "Loading"; nothing on screen does. Run with `-state loading` to look for as long as you like.

### What counts

- A session shorter than a minute leaves no ring and is not kept.
- A **full session** ran for as long as it was planned to. Pauses don't count towards it.
- **Days in a row** need one full session a day. Today can't end a streak while it is still open.
- **The long break** comes after every fourth full session of the day. You can change the four, or turn it off.
- A session that ran out while the app was closed ended when it ran out, not when you came back.
- One that runs past midnight belongs to the day it began.
- Correcting a length, in steps of five minutes, keeps its pauses, and judges again whether it was full. It can't be corrected into the future.

The rules are in `Models` and tested in `RunningTests.swift` and `LedgerTests.swift`.

## Folders

| Folder | What is in it |
| --- | --- |
| `Basalt/App` | Entry point, `AppEnvironment` (where everything is wired together), `Router`, `RootView`, debug launch arguments |
| `Basalt/Models` | `Running`, `Session`, `Project`, `Garden`, `Day`, `Ledger`, `HourPattern`, `Stretch`, `MinuteDial`, settings |
| `Basalt/Services` | `GardenRepository`, its file and in-memory versions, sample data, clock, haptics, sound, notification |
| `Basalt/ViewModels` | One for each screen and form, `LoadState`, `NoticeViewModel` for failures and Undo, and `Wording`, which turns numbers and dates into sentences |
| `Basalt/DesignSystem` | Colours, type, motion, icons, moods, the layouts of home and garden, the picture cache, the SVG path parser |
| `Basalt/Views/Components` | The sand and the stone at home, garden plots, the patterns field, sliders, bottom sheet, loading, low row |
| `Basalt/Views/Screens` | One file for each screen or sheet, with previews |
| `Relief` | The painter: grains, ridges, shadow, light, and the stone. It knows nothing about the app |
| `BasaltTests` | Unit tests |

`Relief` is a separate target so that it is optimised in debug builds too. Without that a picture takes seconds.

## Make it yours

**Colours.** `DesignSystem/Palette.swift` has two palettes, `dark` and `light`. The only colour is `moon`. The sand itself is a `Film` in `Relief/Exposure.swift`: how bright it is, how much light the sky adds, and the contrast. The tests fail if text drops below 4.5:1. The launch colour is separate, in `Assets.xcassets/LaunchGround`.

**The light.** `SandScenes.bearing` is where it comes from, and `height` in the same file is how low it is. The stone, every shadow and the icon follow the bearing.

**The rake.** `SandPainter.ridge` is the shape of one ridge and how much each pass differs from the last. `StageLayout.spacing` decides how fine the rake is for a length, so that the rings always end above the time.

**The stones.** `Pebble` lists the shapes, and `Pebble.outline` in `StoneMood.swift` gives each as a few waves on a circle. Add a case and it appears in the project form.

**Type.** `DesignSystem/Typography.swift` names every style. Basalt uses the system font: its compressed width for the time and titles, its standard width for the rest.

**Icons.** `DesignSystem/Icon.swift` holds each icon as SVG path data on a 24-point grid. Paste the `d` attribute of a stroked icon as a new case.

**The sound.** Replace `Resources/Sounds/bowl.wav`. It is also what the notification plays, so keep it under 30 seconds.

**App icon.** `AppIconArtwork.swift` paints it, pale and dark. Launch a debug build with `-exportIcon YES` and copy the two PNGs from the paths it prints into `Assets.xcassets/AppIcon.appiconset`.

## Change where data is kept

Everything goes through the `GardenRepository` protocol. The shipped one, `FileGardenRepository`, keeps a single JSON file at `Application Support/Basalt/garden.json`. It writes atomically and never overwrites a file it can't read. Starting over keeps a damaged one next to it as `garden-unreadable-<time>.json`.

To use SwiftData, CloudKit or a server, write a type that conforms to the protocol and pass it to `AppEnvironment` in `AppEnvironment.live()`. Three things to keep:

- `update` receives an edit, not a finished garden. Apply it to the latest stored value.
- `startOver` may only leave a garden behind that is really damaged. Throw `stillReadable` for one that opens.
- Send on `changes()` after every successful write. That is how open screens know to reload.

## Launch arguments

Debug builds only. Set them in the scheme under Run, Arguments.

| Argument | Values |
| --- | --- |
| `-screen` | `home` `choose` `garden` `patterns` `projects` `settings`, or a sheet: `session` `note` `project` `new` `filter` `startover` |
| `-state` | `loading` `empty` `loaded` `error` `damaged` |
| `-appearance` | `dark` `light` |
| `-now` | A local time such as `2026-12-24T16:30`. The clock runs on from it |
| `-minutes` | `1` to `90`: the length on the dial |
| `-run` | How far into a session, such as `14:20` |
| `-pause` | The same, paused there |
| `-rest` | How far into a break, such as `3:12` |
| `-finish` | Minutes of a session that has just finished, such as `25` |
| `-today` | `empty`, for a day not begun |
| `-only` | `0` to `4`: the sample project the garden is narrowed to. `none`: a project with no sessions |
| `-hour` | `0` to `23`: the hour being read in Patterns |
| `-writes` | `fail`, so every save is refused |
| `-exportIcon` | `YES` |

Everything except `-screen`, `-appearance`, `-hour` and `-exportIcon` switches to a garden in memory, so it never touches saved data. So do the `session`, `note` and `project` sheets. `error` works again from a second and a half after launch, so Try again can be seen working. `damaged` stays until it is started over.

## Accessibility

- With VoiceOver the stone is one adjustable control: swipe up or down for the length. While a session runs it is a button that pauses, with "End early" as a custom action, so there is no hold to learn.
- Every stone in the garden reads its project, length, time, whether it was ended early, and its note. Patterns is read an hour at a time.
- Text follows Dynamic Type. At the largest sizes the time gets smaller so the words have room, and what still doesn't fit scrolls. Nothing is left out.
- With Reduce Motion on, movement becomes a short fade and the lit edge of the stone stays still.
- A failed save and Undo are announced, and Undo stays longer when VoiceOver is on.

## Tests

Run them with Command-U, or:

```
xcodebuild test -project Basalt.xcodeproj -scheme Basalt -destination 'platform=iOS Simulator,name=<your simulator>'
```

They cover elapsed time through pauses, absence, clock changes and midnight; full sessions, streaks, long breaks and hours, including the hour that happens twice; corrections and Undo; every view model through empty, loaded, failed and retry; when notifications are asked for and scheduled; saving and reopening the garden, including damaged, older and newer files, and starting over from every screen; the rings staying clear of the words for every length on four sizes of phone; the garden's layout; the path parser; and text contrast. A few put the real screens in a window to check loading, what VoiceOver can reach, target sizes and the largest text. There are no UI tests.

## Licences

Basalt has no third-party code, fonts or pictures. The sand and stones are computed, and `bowl.wav` was synthesised for it. The system font belongs to Apple and is used through the system, not included.

## Credits
**Developed by Bryl Lim**

Bryl is a full-stack engineer who builds modern web and mobile apps, currently focused on generative AI. He loves turning rough ideas into things people actually use.

[Website](https://bryllim.com) · [GitHub](https://github.com/bryllim) · [LinkedIn](https://linkedin.com/in/bryllim) · [X](https://x.com/bryllim_) · [Instagram](https://instagram.com/bryl.lim)
