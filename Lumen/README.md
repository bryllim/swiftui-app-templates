# Lumen

A minimal habit tracker for iPhone. Each habit is a light. Press and hold to turn it on, and the room gets a little brighter with every one you do. Morning habits are cool white and evening ones are amber, so a full day runs from one to the other.

SwiftUI, Swift 6, iOS 17 and later. No packages, no network, no SF Symbols. UIKit is used in two places SwiftUI doesn't cover: haptics (`Haptics.swift`), and on iOS 18 and later a pan gesture that leaves vertical swipes to the page (`SidewaysDrag.swift`). On iOS 17 that gesture falls back to a SwiftUI drag.

| Today | Holding a light | Today, in the light appearance |
| --- | --- | --- |
| ![One habit's disc, part lit, in a dark room](Docs/home-dark.png) | ![Light spreading from under a finger](Docs/hold.png) | ![The same screen on a pale ground](Docs/home-light.png) |

| As a list | The year | A habit |
| --- | --- | --- |
| ![Every habit due today in rows](Docs/list.png) | ![A year of dots, brighter for fuller days](Docs/year.png) | ![Twelve weeks of one habit as a curve of light](Docs/detail.png) |

## What it does

- **Today** shows one habit at a time. Hold its disc for 0.8 seconds to light it; the light grows from under your finger, follows it, and dies back if you let go early. Hold a lit one to put it out. Swipe sideways for the next habit, or pull up to see them all as a list.
- **Counted habits**, such as eight glasses of water, fill the way the moon does. Drag round the edge of the disc to set how many.
- **A habit's page** draws its last twelve weeks as a line that rises and brightens with how much of each week was done. A sentence under it says how the last four weeks compare with the four before. Tap or slide along the days to read one, and put it right if it is wrong. Notes, pause and delete are below.
- **The year** has a dot for every day, as bright as the day was full. Slide a finger over it to read any day, narrow it to one habit, or go back to an earlier year.
- **Schedules** are every day, chosen weekdays, or a number of times a week.
- **Settings** cover the hour your day ends, the appearance, the first day of the week, haptics, order, and deleting everything.

## The character

Lumen's mascot is the light itself. It has no face: it shows how it is by how much light it holds. It breathes when it is full and leans towards your finger, and every empty and error screen shows it. Its moods are in `LumenState`, drawn by `LumenView.swift`.

| Mood | When |
| --- | --- |
| `asleep` | Nothing here yet: dark, with one lit edge |
| `rising` | A day before your first habit: a thin crescent coming up |
| `awake` | Everything due today is done: full, and breathing |
| `fading` | A habit that was deleted: the last of the light |
| `eclipsed` | Something could not be opened or saved |

![No habits yet: the light asleep](Docs/empty.png)

## Quickstart

1. Open `Lumen.xcodeproj` in Xcode with an iOS 17 or later simulator.
2. Run the `Lumen` scheme. The first launch has eight sample habits, taken up one by one since early January.
3. To run on a phone, choose your team under Signing & Capabilities and change the bundle id.

`project.yml` is the source of the Xcode project. If you add or move files outside Xcode, run `xcodegen generate`. You don't need XcodeGen just to open and build.

To ship without sample habits, change the seed in `AppEnvironment.live()` to `Journal()`.

## How it is built

Four rules explain most of the code.

**A day is a date, not a moment.** `Day` is a whole number of days with no time zone. `DayClock` is the only place that turns a moment into a `Day`, by reading the wall clock and the hour the day ends. Streaks are arithmetic on whole days, so daylight saving and travel can't break them.

**Editing a habit never rewrites its past.** Schedules are kept as dated revisions. If you change "every day" to "three times a week" today, last month is still judged by the old rule. Days already done stay done when a goal changes.

**View models hold state; views draw it.** Each screen's view model is `@MainActor @Observable`, owns one `LoadState`, takes its repository and clock through its initialiser, and doesn't import SwiftUI. Models are `Codable` and `Sendable` values.

**A disc at rest is a picture.** `LightDisc` is a dozen gradients, blurs and masks, drawn live only while its light is changing. Everywhere else `SettledDisc` draws it once and moves the image, so paging doesn't redraw it for every frame.

```mermaid
stateDiagram-v2
    [*] --> loading
    loading --> loaded: the journal has something to show
    loading --> empty: it has nothing yet
    loading --> failed: it can't be read
    failed --> loading: Try again
    failed --> empty: Start a new journal, if the file is damaged
    empty --> loaded: a habit is added
    loaded --> loaded: something in the journal changed
    loaded --> empty: the last habit is deleted
```

While a screen loads it shows its own outline: unlit discs, bars where the words will be, faint dots for days. One light crosses the whole screen every five seconds, and whatever it passes catches it. How that works:

- Each outline sits where the real screen will. Bars are laid out as real text that is never drawn, so they wrap and grow with the text size. A sheet or a habit's page takes names, goals and schedules from Today, which has nearly always loaded first.
- Nothing appears for the first 0.3 seconds, so a quick load shows no outline at all.
- With Reduce Motion on, the light stays still near the middle.
- VoiceOver says "Loading". Nothing on screen does.

`Skeleton.swift` has the timing and the light, `SkeletonMarks.swift` the bars, discs and dots. To add an outline for a new screen, build it from those marks and pass it to `LoadingStage` along with the content. Run with `-state loading` to look at one for as long as you like.

`failed` covers three cases. A damaged file can never be read, so Today, Year and Settings also offer a new journal, after asking once. The damaged file stays beside the new one as `journal-unreadable-<time>.json`. A file the phone wouldn't hand over, or one saved by a newer Lumen, is never moved, and the new journal isn't offered.

A failed save does not leave `loaded`. The screen keeps what it had and shows a short notice.

```mermaid
stateDiagram-v2
    state "Unlit" as Unlit
    state "Light growing" as Growing
    state "Lit" as Lit
    state "Everything lit" as All
    [*] --> Unlit
    Unlit --> Growing: press
    Growing --> Unlit: let go early, or saving fails
    Growing --> Lit: held for 0.8 s and saved
    Lit --> Unlit: hold again
    Lit --> All: it was the last one due
    All --> Unlit: hold any light
    Lit --> Unlit: the day ends
    All --> Unlit: the day ends
```

### How streaks are counted

- An unscheduled or paused day neither adds to a streak nor ends it, even if you did the habit anyway. The exception is a paused day the schedule asks for: doing it still counts.
- Today can't end a streak while it is still open.
- "Times a week" habits count in weeks. A week you couldn't have finished, because the habit began or paused partway through, is skipped.
- Switching between days and weeks starts a new count, because the two can't be added.
- After flying west, a day already lit "tomorrow" still counts.

The rules live in `Models/HabitHistory.swift` and are tested in `LumenTests/RunTests.swift`.

## Folders

| Folder | What is in it |
| --- | --- |
| `Lumen/App` | Entry point, `AppEnvironment` (where everything is wired together), `Router`, debug launch arguments |
| `Lumen/Models` | `Day`, `DayClock`, `Schedule`, `Habit`, `HabitHistory`, `DaySummary`, `Journal` |
| `Lumen/Services` | `HabitRepository`, its file and in-memory versions, sample data, clock, haptics |
| `Lumen/ViewModels` | One per screen, `LoadState`, and `Wording`, which turns dates, counts and trends into sentences |
| `Lumen/DesignSystem` | Colours, light temperature, type, motion, metrics, icons, film grain, the SVG path parser |
| `Lumen/Views/Components` | The disc and its light, the home stage, year and curve charts, loading outlines, bottom sheet, navigation, controls |
| `Lumen/Views/Screens` | One file per screen, each with previews |
| `LumenTests` | Unit tests |

## Make it yours

**Colours.** `DesignSystem/Palette.swift` has two palettes, `dark` and `light`, both neutral. The only colour is in `DesignSystem/Temperature.swift`: four stops from morning to evening for each appearance. Change those and every disc, halo, dot and curve follows. The tests fail if text drops below 4.5:1 contrast in any room, lit or not. The launch colour is separate, in `Assets.xcassets/LaunchGround`.

**Type.** `DesignSystem/Typography.swift` names every style. To swap the font, add the file to `Resources/Fonts`, list it under `UIAppFonts` in `project.yml`, and put its PostScript name in `Typeface`. A debug build stops at launch if a font didn't load. Figtree is variable, and weights are values on the `wght` axis.

**Icons.** `DesignSystem/Icon.swift` holds each icon as SVG path data on a 24-point grid. Paste the `d` attribute of a stroked icon as a new case. The parser reads all the SVG path commands, including arcs.

**The light.** `LightDisc.swift` puts a disc together, `DiscSpheres.swift` draws the unlit and lit spheres, and `DiscShapes.swift` has the halo and corona. `LumenView.swift` uses the same disc for the empty and error screens, in the moods listed under The character.

**The layout of today.** `HomeLayout.swift` is plain arithmetic for where discs sit and where touches land. Drawing and gestures both read it, so change it there and they stay in step.

**App icon.** `AppIconArtwork.swift` draws it. Launch a debug build with `-exportIcon YES` and copy the PNG from the path it prints into `Assets.xcassets/AppIcon.appiconset`.

## Change where data is kept

Everything goes through the `HabitRepository` protocol. The shipped one, `FileHabitRepository`, keeps a single JSON file at `Application Support/Lumen/journal.json`. It writes atomically and never overwrites a file it can't read. `startOver()` renames a damaged file and begins an empty journal without the samples.

To use SwiftData, CloudKit or a server, write a type that conforms to the protocol and pass it to `AppEnvironment` in `AppEnvironment.live()`. Two things to keep:

- `update` receives an edit, not a finished habit. Apply it to the latest stored value, so two screens can't undo each other's work.
- Send on `changes()` after every successful write. That is how open screens know to reload.

## Launch arguments

Debug builds only. Set them in the scheme under Run, Arguments.

| Argument | Values |
| --- | --- |
| `-screen` | `today` `list` `year` `settings` `detail` `create` `edit` `arrange` `day` `delete` |
| `-state` | `loading` `empty` `loaded` `error` |
| `-appearance` | `dark` `light` |
| `-lit` | `none` `some` `all` |
| `-now` | A local time such as `2026-03-13T01:20` |
| `-habit` | `0` to `7`: the sample habit that `today` starts on and `detail` and `edit` open |
| `-writes` | `fail`, so every save is refused |
| `-exportIcon` | `YES` |

`-state`, `-lit`, `-now` and `-writes` switch to an in-memory journal, so they never touch saved data. `error` recovers after four seconds, so Try again can be seen working. Start a new journal works too, for as long as the error is on screen. Use `-screen detail`, `edit` and `delete` together with `-state loaded`, because they refer to sample habits.

## Accessibility

- With VoiceOver, a disc is a button that lights with a double tap; there is no hold to learn. "Open details" is a custom action, and rows in Reorder have "Move up" and "Move down".
- The year and a habit's twelve weeks are read a day at a time with a swipe up or down, and by the week or month with custom actions.
- Text follows Dynamic Type. At accessibility sizes today is always a list, navigation shows its names, and in sheets the main button moves from the bottom edge to the end of the form, so the form keeps the space. Display type stops growing before it crowds out the text you need to read.
- With Reduce Motion on, lights stop breathing and movement becomes a short fade.
- Done and not done differ in words as well as in light.

## Tests

Run them with Command-U, or:

```
xcodebuild test -project Lumen.xcodeproj -scheme Lumen -destination 'platform=iOS Simulator,name=<your simulator>'
```

They cover the view models through loading, empty, loaded, failed and retry; failed saves; streaks across schedules, pauses, year ends and travel; weekly brightness and the trend sentence; the end of the day in several time zones across daylight saving changes; saving and reopening the journal, including damaged files, and starting over without losing one; layout and touch arithmetic; the path parser; and text contrast. A few put the real screens in a window to check what VoiceOver can reach and to add a habit from start to finish. There are no UI tests.

## Font licence

Figtree is under the SIL Open Font License 1.1. The licence is in `Lumen/Resources/Fonts` as `OFL-figtree.txt`. Keep it with the font if you redistribute it.

## Credits
**Developed by Bryl Lim**

Bryl is a full-stack engineer who builds modern web and mobile apps, currently focused on generative AI. He loves turning rough ideas into things people actually use.

[Website](https://bryllim.com) · [GitHub](https://github.com/bryllim) · [LinkedIn](https://linkedin.com/in/bryllim) · [X](https://x.com/bryllim_) · [Instagram](https://instagram.com/bryl.lim)
