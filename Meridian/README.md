# Meridian

A trip planner for iPhone. The next trip is a small instrument: a globe in a set of rings, with the flight drawn across it as a lit line. Each ring stands for something to get ready, and comes into line as it gets done.

SwiftUI, Swift 6, iOS 17 and later. No packages, no network, no SF Symbols, no Metal. UIKit is used in seven places SwiftUI doesn't cover: haptics (`Haptics.swift`), number keyboards (`Entry.swift`), a clock that ticks with the screen (`FrameClock.swift`), scrolling the page under something being dragged (`PageScroller.swift`), telling a swipe from a tap (`TouchSensor.swift`), and on iOS 18 and later two gestures that leave vertical swipes to the page (`SidewaysDrag.swift`, `LiftDrag.swift`). On iOS 17 those gestures fall back to SwiftUI ones.

| Now | The plan | Now, in the light appearance |
| --- | --- | --- |
| ![Twelve days to go, and the instrument part way in line](Docs/home-dark.png) | ![A day hour by hour, with a flight across nine time zones](Docs/plan.png) | ![The same screen in bare aluminium on white](Docs/home-light.png) |

| A flight | Packing | Every trip |
| --- | --- | --- |
| ![The route on the globe over a ruler of day and night](Docs/flight.png) | ![Bags with what is in them](Docs/pack.png) | ![Trips past and to come on one line](Docs/trips.png) |

## What it does

- **Now** shows what comes next. Before a trip that is the days to go and what is still to do. During one it is the time to leave, with the clock here and the clock at home. Afterwards it is how far you went. Drag the instrument to turn it.
- **Plan** is the whole trip down one ruler. Sunlight and night are behind it, worked out from where you will be. A flight across time zones has both clocks on one bar. Hold something and drag it to change its time. The new time and day show as you go, and the page scrolls when you reach its edge. Anything that clashes, or leaves too little time to change, says so.
- **Long stretches are folded.** An hour is 24 points tall. In the middle of anything over four hours it is 8, and a break in the bar and the ticks marks where that starts and stops. Hours with nothing in them are folded too. Something dropped there lands on a quarter, half or whole hour, whichever is the finest a finger can find. Dropped on the name of a day it goes to that day, at the time it had.
- **Pack** lists each bag, and suggests what is missing from the length of the trip, the latitude and the month. It is not a forecast, and the screen says so. Swipe a row to change or remove it.
- **An item's page** has a flight's route on the globe, the light along the way, and both clocks. Slide along the ruler to see where you will be at any time.
- **Trips** puts past and future trips on one line with today between them. A past trip stays readable in full. Swipe one to edit or delete it.
- **Money** adds up spending by day in your own currency, and converts between thirty currencies. The rates are fixed samples. Replace them before anyone relies on them.
- **Settings** cover the appearance, the clock, kilometres or miles, your currency, and haptics.

## The character

Meridian's mascot is the instrument. It has no face. How it feels is in how the rings stand to each other, how they move and how much light is on them. It turns under your finger, runs on when you let go, and settles back. Every empty and error screen has it, and so does the app icon. The moods are in `Mood`, and `GyroAttitude.swift` says how each one stands.

| Mood | When |
| --- | --- |
| `idle` | Nothing here yet: the rings at rest at different angles |
| `planning` | A trip ahead: each ring as far in line as its work is done |
| `aligned` | Everything booked, collected and packed: all the rings in one plane |
| `travelling` | A trip under way, and on a flight's page: in one plane, turning slowly for a while |
| `home` | A trip that is over: closed flat and facing you, with the lamps low |
| `lost` | Something could not be opened or saved: dark, and off its axis |

The three inner rings are bookings, papers and packing, from the outside in. The outer ring is a day of twenty-four hours, and its yellow mark is the time of the next journey. Yellow is only ever used for what comes next.

## Quickstart

1. Open `Meridian.xcodeproj` in Xcode with an iOS 17 or later simulator.
2. Run the `Meridian` scheme. The first launch has three sample trips: Japan in twelve days, Lisbon three months ago, and Patagonia next year.
3. To run on a phone, choose your team under Signing & Capabilities and change the bundle id.

`project.yml` is the source of the Xcode project. If you add or move files outside Xcode, run `xcodegen generate`. You don't need XcodeGen just to open and build.

To ship without sample trips, change the seed in `AppEnvironment.live()` to `Logbook()`.

## How it is built

Four rules explain most of the code.

**A moment knows its place.** `Moment` is an instant with the time zone it is read in. A `Day` is a date with no time zone, and is only ever made from an instant and a place. So a flight that lands before it took off, by the clock, is nothing special. Moving a trip by a week keeps the times on the clock, even if daylight saving changes in between.

**The plan is one function of time.** `PlanLayout` gives every instant a height and every height an instant, folds included. The night behind, the line for now, the second clock and an item being dragged all read from it.

**View models hold state; views draw it.** Each view model is `@MainActor @Observable`, owns one `LoadState`, and gets its repository, its clock and the open trip from the `Desk` passed to its initialiser. None imports SwiftUI. Models are `Codable` and `Sendable` values.

**The instrument is a picture.** `Gimbal` is a small ray tracer that runs on the CPU, away from the main thread. It is a target of its own so that it is always optimised, in debug builds too. `GyroStage` steps the springs and asks for pictures while something moves. When it comes to rest it takes one last sharp picture and stops.

```mermaid
stateDiagram-v2
    [*] --> loading
    loading --> loaded: there is something to show
    loading --> empty: there is nothing yet
    loading --> failed: it can't be read
    failed --> loading: Try again
    failed --> empty: start with no trips, if the file is damaged
    empty --> loaded: something is added
    loaded --> loaded: the logbook changed
    loaded --> empty: the last thing is deleted
```

While a screen loads it shows its own outline, lit by one slow pass of light. Nothing appears for the first 0.3 seconds, so a quick load shows no outline at all. With Reduce Motion on the light stays still. VoiceOver says "Loading"; nothing on screen does.

A change that can't be saved does not leave `loaded`. The screen keeps what it had and shows a short notice. A form stays open with everything typed in it.

Everything deleted can be undone. There is one `NoticeBoard`, on the `Desk`, and one place that shows it, over the sheets. So a sheet that deletes something and closes leaves its Undo behind.

```mermaid
stateDiagram-v2
    [*] --> idle: no trip
    idle --> planning: a trip is planned
    planning --> aligned: the last thing is done
    aligned --> planning: something new to do
    planning --> travelling: the first day comes
    aligned --> travelling: the first day comes
    travelling --> home: the last thing ends
    home --> planning: the next trip takes its place
```

## Folders

| Folder | What is in it |
| --- | --- |
| `Gimbal` | The instrument's renderer: rings, globe, light, engraving |
| `Meridian/App` | Entry point, `AppEnvironment` (where everything is wired together), debug launch arguments |
| `Meridian/Models` | `Day`, `Trip`, `PlanLayout`, `Connections`, `Readiness`, `Packing`, `Money`, the atlas, great circles and sunlight |
| `Meridian/Services` | `TripRepository`, its file and in-memory versions, sample trips, clock, haptics |
| `Meridian/ViewModels` | One per screen or sheet, `LoadState`, and `Wording`, which turns times, dates and money into words |
| `Meridian/DesignSystem` | Colours, type, motion, metrics, icons, the SVG path parser |
| `Meridian/DesignSystem/Gyro` | How the instrument is drawn up, how it stands in each mood, and how it moves |
| `Meridian/Views/Components` | The instrument, the plan's page and rows, rulers, bottom sheet, navigation, form rows, loading outlines |
| `Meridian/Views/Screens` | One file per screen or sheet, each with previews |
| `MeridianTests` | Unit tests |

## Make it yours

**Colours.** `DesignSystem/Palette.swift` has two palettes, `dark` and `light`. `sign` is the one colour, for what comes next. The tests fail if text drops below 4.5:1 contrast anywhere between night and day. The launch colour is separate, in `Assets.xcassets/LaunchGround`.

**The instrument.** `GyroDesign.swift` lists the rings, their sizes and what is engraved on them. `Gimbal/Studio.swift` has the lamps, the two metals and the yellow of the lit line.

**Type.** `DesignSystem/Typography.swift` names every style. To swap the font, add the files to `Resources/Fonts`, list them under `UIAppFonts` in `Info.plist`, and put their PostScript names in `Typeface`. A debug build stops at launch if a font didn't load.

**Icons.** `DesignSystem/Icon.swift` holds each icon as SVG path data on a 24-point grid. Paste the `d` attribute of a stroked icon as a new case.

**Places.** `Models/AtlasEntries.swift` has an airport or a city on each line, with its position and time zone. Add a line and it can be searched for.

**Money.** `Currency.all` in `Models/Money.swift` has the sample rates.

**Connections.** `Connections.needed` says how many minutes to allow between one journey and the next.

## Change where data is kept

Everything goes through the `TripRepository` protocol. The shipped one, `FileTripRepository`, keeps a single JSON file at `Application Support/Meridian/logbook.json`. It writes atomically and never overwrites a file it can't read. If the file is damaged, or comes from a newer version, the error screen also offers to start with no trips. That moves the file aside, in the same folder, as `logbook-unreadable-` and the time. It is never deleted.

"Today" follows one rule, in `Logbook.today`: the phone's date before and after a trip, and the date where you are during it.

To use SwiftData, CloudKit or a server, write a type that conforms to the protocol and pass it to `AppEnvironment` in `AppEnvironment.live()`. Two things to keep:

- `update` receives an edit, not a finished trip. Apply it to the latest stored value, so two screens can't undo each other's work.
- Send on `changes()` after every successful write. That is how open screens know to reload.

## Launch arguments

Debug builds only. Set them in the scheme under Run, Arguments.

| Argument | Values |
| --- | --- |
| `-screen` | `now` `plan` `pack` `trips` `trip-new` `trip-edit` `item` `item-new` `item-edit` `papers` `thing` `thing-new` `bag` `money` `expense` `expense-new` `convert` `settings` `start-over` |
| `-state` | `loading` `empty` `loaded` `error` `unreadable` `stuck` |
| `-when` | `before` `ready` `during` `after`: twelve days before the sample trip, the evening before with everything done, its fifth day, or two days after it |
| `-trip` | `japan` `lisbon` `patagonia` |
| `-item` | `flight` `train` `stay` `place` `reservation`: what `item` and `item-edit` open |
| `-appearance` | `dark` `light` |
| `-writes` | `fail`, so every save is refused |

`-state`, `-when`, `-trip` and `-writes` switch to trips kept in memory, so they never touch saved data. `error` recovers after four seconds, so Try again can be seen working. `unreadable` never recovers, so it offers to start with no trips. With `stuck` that fails too. Use `item`, `thing`, `bag` and `expense` together with `-state loaded`, because they refer to sample trips. Only Lisbon has expenses, so use `money` and `expense` with `-trip lisbon`.

## Accessibility

- Everything a drag does has another way. On the plan, "15 minutes earlier" and "15 minutes later" are custom actions. Rulers move with a swipe up or down. Rows that swipe have Edit, Change, Delete or Remove as actions.
- The readiness scales are read in full, as in "12 of 13 booked".
- Text follows Dynamic Type. At accessibility sizes times stand above titles on the plan, and sheets let their main button scroll with the form. Reading text stops growing at 40 points, where a word still fits across the narrowest phone.
- With Reduce Motion on the instrument doesn't swing or spin, and movement becomes a short fade.
- What comes next is marked in words as well as in yellow.

## Tests

Run them with Command-U, or:

```
xcodebuild test -project Meridian.xcodeproj -scheme Meridian -destination 'platform=iOS Simulator,name=<your simulator>'
```

They check great-circle distances, sunrise and sunset against published figures; time zones across daylight saving and the date line; days grouped by local date; overlaps and tight connections; readiness; folding and both clocks on the plan; rounding of money; packing suggestions; saving and reopening the logbook, and putting a damaged one aside; dragging, dropping and swiping; the date shown on each side of a trip; every view model through loading, empty, loaded, failed and retry; undo, from every sheet that deletes something; how the instrument stands, settles and catches the light; and text contrast. Some put the real screens in a window to check what VoiceOver can reach, that a day on the ruler scrolls to it, and that the last row clears the navigation. There are no UI tests, so nothing here moves a real finger.

## Font licence

Barlow is under the SIL Open Font License 1.1. The licence is in `Meridian/Resources/Fonts` as `OFL-barlow.txt`. Keep it with the font if you redistribute it.

## Credits
**Developed by Bryl Lim**

Bryl is a full-stack engineer who builds modern web and mobile apps, currently focused on generative AI. He loves turning rough ideas into things people actually use.

[Website](https://bryllim.com) · [GitHub](https://github.com/bryllim) · [LinkedIn](https://linkedin.com/in/bryllim) · [X](https://x.com/bryllim_) · [Instagram](https://instagram.com/bryl.lim)
