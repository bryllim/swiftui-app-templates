# Cirrus

A weather app for iPhone that is a window. One cloud hangs over the sea under the real sun and moon of the place you chose. Drag sideways and the day goes by: the light turns, the cloud changes, rain falls and passes.

**The weather is sample data.** The app invents it from the place, the date and the hour, and says so on the home screen and in Settings. It is not a forecast. The sun, the moon, day length and time zones are calculated and real. [Swapping the data layer](#swapping-the-data-layer) shows where real weather goes.

SwiftUI, Swift 6, iOS 17 and later. No packages, no network, no SF Symbols. UIKit and Core Animation are used where SwiftUI has no equivalent: the moving layers of the sky (`SkyView.swift`, `WindView.swift`), the status bar (`StatusBarCover.swift`), haptics, memory warnings, and on iOS 18 and later a pan gesture that leaves vertical swipes to the page (`SidewaysDrag.swift`).

| Golden hour | Noon | Storm |
| --- | --- | --- |
| ![A warm cloud over the sea before sunset](Docs/home-dark.png) | ![A white cloud in a blue sky](Docs/home-light.png) | ![A dark cloud with rain and light under it](Docs/storm.png) |

| Pulled up | Places | No places |
| --- | --- | --- |
| ![Hours, days and wind as lines on deep water](Docs/detail.png) | ![Five strips, each with its own sky](Docs/places.png) | ![A small fair-weather cloud alone](Docs/empty.png) |

## What it does

- **Home** shows one place at one moment: the temperature, one sentence about what comes next, and the cloud. Drag sideways anywhere to move through time, from a day ago to ten days ahead. Tap the ruler to come back to now, and tap the cloud to give it a nudge.
- **Pull up** for the detail, drawn straight on the sky: the next 24 hours, the next hour's rain, ten days, wind, the path of the sun and moon, and UV, humidity, pressure and visibility. Each drawing has one sentence that says what it means. The page rests on the window or on the detail, never between them. Tap a day to see its sky.
- **Places** are strips of their own live skies, stacked. Tap one to open it, swipe left to remove it, and use Arrange to drag them into order. Removing one always offers Undo.
- **Add a place** searches a built-in list of 233 cities, with or without accents.
- **Settings** has units for temperature, wind, pressure and rain. Twelve or twenty-four hours follows the phone's region.

## The character

The mascot is the cloud. It has no face. It shows how things are by its shape and by the light on it, and it stands in every empty and error state. The moods are in `Portrait.Mood`, drawn by `Portrait.swift` and shown by `CloudMark.swift`. Home shows its moods in the full sky instead.

| Mood | When |
| --- | --- |
| `clear` | A search that finds nothing, and clear days: a few thin wisps |
| `gathering` | Beginning again after a damaged file: a cloud half formed |
| `fair` | No places yet, and dry days: small, bright and rounded |
| `raining` | Days with rain or snow: grey, with rain falling from it |
| `storm` | Days with thunder: a tower lit from inside |
| `lost` | Something could not be opened, and days of fog: a flat bank with no shape |

Adding a place closes the search and its cloud forms over it. That is the app's finish moment.

## Quickstart

1. Open `Cirrus.xcodeproj` in Xcode with an iOS 17 or later simulator.
2. Run the `Cirrus` scheme. The first launch has five places. The first has broken cloud and a good sunset today and rain tomorrow; the others show a storm, snow, fog and a clear sky.
3. To run on a phone, choose your team under Signing & Capabilities and change the bundle id.

`project.yml` is the source of the Xcode project. If you add or move files outside Xcode, run `xcodegen generate`. You don't need XcodeGen just to open and build.

To ship without the first places, pass `Atlas()` in `AppEnvironment.live()`.

## How it is built

**The renderer is a library.** `SkyEngine` knows nothing about weather or places. It is given a `SkyMoment` (where the lights are, how much cloud, fog and rain) and returns pictures. `SkyDirector` in the app turns a place, an instant and its weather into that moment.

**A cloud is made once and printed under any light.** A cloud is a block of vapour that light is marched through. The result is a plate with no colour: how solid it is, and how much light reaches the eye from above, from below, from 25 positions of the sun, and from lightning. Printing a plate for one moment takes a few milliseconds, which is why the light can follow a finger. Plates are kept in the system's cache folder; one that is missing or damaged is made again.

**Clouds are made on the graphics chip.** `CloudKernels.swift` holds the compute kernels as source text, which `CloudPress` compiles once off the main thread. `CloudVolume` and `CloudBake` do the same work on the processor if that fails. Both have to make the same cloud, and a test compares them. If you change the recipe, change it in both and raise `PlateStore.edition`.

**View models hold state; views draw it.** Each view model is `@MainActor @Observable`, takes its storage, weather and clock through its initialiser, and doesn't import SwiftUI. Models are `Codable` and `Sendable` values in metric units. Units are applied when a number is shown.

**Words are measured, not guessed.** Every printed sky comes with a map of how bright it is. `Ink` reads the part behind the words and picks white or night blue, with a faint filter if it needs one to reach 4.5:1. The status bar takes the same ink, through the `StatusInk` preference, so it goes with the sky and not with the phone's light or dark setting. Sheets and the keyboard still follow the phone.

```mermaid
stateDiagram-v2
    [*] --> loading
    loading --> loaded: weather arrives
    loading --> loaded: it doesn't, but an older copy still reaches today
    loading --> empty: no places are followed
    loading --> failed: there is nothing to show
    failed --> loading: Try again
    failed --> empty: Start with no places, if the file is damaged
    empty --> loaded: a place is added
    loaded --> loading: another place is opened
    loaded --> empty: the last place is removed
```

Older weather is labelled: "Could not update, showing weather 20 minutes old", with a way to try again.

While a screen loads, bars stand exactly where its words will be, and one slow light passes over them. Nothing shows for the first 0.3 seconds. With Reduce Motion the light stays still. VoiceOver hears what is loading once.

A damaged file of places can never be read, so Home, Places and Settings also offer to start with no places, after asking once. The damaged file stays beside the new one as `atlas-unreadable-<time>.json`. A good file, a file the phone wouldn't hand over, and one saved by a newer version are never moved, and the choice isn't offered.

```mermaid
stateDiagram-v2
    state "Sketch on screen" as Sketch
    state "Being made" as Making
    state "Finished" as Finished
    [*] --> Finished: it is in memory or on disk
    [*] --> Sketch: it isn't
    Sketch --> Making: the cloud on screen goes first
    Making --> Finished: the sketch is replaced
    Finished --> [*]: memory is needed, the copy on disk stays
```

## Folders

| Folder | What is in it |
| --- | --- |
| `SkyEngine` | The renderer: air, clouds, fog, rain, the cloud portraits and the strips in Places |
| `Cirrus/App` | Entry point, the status bar, `AppEnvironment` (where everything is wired together), what lies over what, debug launch arguments |
| `Cirrus/Models` | `Place`, `Forecast`, `Conditions`, sun and moon, `Outline` (the sentence), `Almanac` and `Remarks` (the detail), units |
| `Cirrus/Services` | Storage, sample weather, the city list, clock, haptics, and `SkyDirector` |
| `Cirrus/ViewModels` | One per screen, `LoadState`, `Router`, and `SkyConductor`, which keeps the sky up to date |
| `Cirrus/DesignSystem` | Ink, type, motion, metrics, icons, the SVG path parser |
| `Cirrus/Views/Components` | The window and its layers, the ruler, the drawings of the detail page, strips, sheet, controls |
| `Cirrus/Views/Screens` | One file per screen, each with previews |
| `CirrusTests` | Tests |

## Make it yours

**Light and colour.** There is no palette, because all colour comes from the sky. `SkyEngine/Daylight.swift` decides how a moment is lit: how long twilight lasts, how rose the last light is, how bright the picture is at each height of the sun. `SkyEngine/Atmosphere.swift` is the air itself.

**The clouds.** `SkyEngine/CloudForm.swift` lists each kind as rounded volumes with settings for bumps, edges and base. Raise `PlateStore.edition` after a change.

**Ink.** `DesignSystem/Ink.swift` has the few fixed colours: the two inks, the deep water under the detail page, and the grounds of Places and the sheets. The launch colour is in `Assets.xcassets/LaunchSky`.

**Type.** `DesignSystem/Typography.swift` names every style. To swap the font, add the file to `Resources/Fonts`, list it under `UIAppFonts` in `project.yml`, and change its name in `Typography.swift`.

**Icons.** `DesignSystem/Icon.swift` holds each icon as SVG path data on a 24-point grid with a 1.5-point stroke. Paste the `d` attribute of a stroked icon as a new case.

**The sentences.** `Models/Outline.swift` writes the one under the temperature and `Models/Remarks.swift` those on the detail page.

**Sample weather.** `Services/SampleStory.swift` scripts the first places for two days. `SampleForecastProvider` invents the rest.

## Swapping the data layer

Weather comes through one protocol:

```swift
protocol ForecastProvider: Sendable {
    func forecast(for place: Place, now: Date) async throws -> Forecast
}
```

To use WeatherKit, add the capability to your app id, write a type that asks `WeatherService` for the hourly forecast and fills in a `Forecast` (one `Conditions` an hour, starting on the hour, metric), and pass it to `AppEnvironment` in `AppEnvironment.live()`. Give it a day of the past if you can, because the ruler reaches back that far. Then remove the words "Sample weather" from `HomePage.swift` and `SettingsSheet.swift`, and show the attribution your source asks for.

Places and units go through `AtlasRepository`. The shipped one keeps a JSON file at `Application Support/Cirrus/atlas.json`, writes it atomically, and never overwrites one it can't read. `update` receives an edit, not a finished atlas: apply it to the latest stored value. `CityCatalogue` is the list that search reads, so a real place search can replace it.

## Launch arguments

Debug builds only. Set them in the scheme under Run, Arguments.

| Argument | Values |
| --- | --- |
| `-screen` | `home` `detail` `places` `arrange` `undo` `search` `settings` `startOver` |
| `-state` | `loading` `empty` `loaded` `error` `stale` `partial` `damaged` |
| `-weather` | `clear` `fair` `broken` `overcast` `rain` `storm` `snow` `fog` `turning` |
| `-now` | A time on the clock of the place, such as `2026-06-21T20:20` |
| `-place` | The id of any city in `Cities.json`, such as `tokyo` |
| `-ahead` | Hours to travel from now, such as `5` or `-3` |
| `-appearance` | `dark` `light`, for the sheets |
| `-query` | Text already typed in the search |
| `-writes` | `fail`, so every save is refused |

`-state`, `-weather`, `-now`, `-place`, `-ahead` and `-writes` keep everything in memory, so they never touch saved data. `error` recovers after four seconds, so Try again can be seen working. `partial` is for Places: one strip's weather is missing. `damaged` never recovers by trying again, and offers to start with no places.

## Accessibility

- With VoiceOver, time on Home is one adjustable element: swipe up or down to move by an hour. Its actions go to the next or previous day and back to now.
- Places have "Move up", "Move down" and "Remove" as actions. With VoiceOver on, Undo stays until the next change instead of leaving after six seconds.
- Every drawing on the detail page is read as its sentence and its values.
- Text follows Dynamic Type to the largest size. Words that reach the cloud push it down and the page scrolls.
- With Reduce Motion, clouds stand still, lightning is off, and movement becomes a fade. Lightning never strobes for anyone: each flash rises and fades slowly.

## Tests

Run them with Command-U, or:

```
xcodebuild test -project Cirrus.xcodeproj -scheme Cirrus -destination 'platform=iOS Simulator,name=<your simulator>'
```

They cover the sun, moon and day length against published values; units; the sentence for many shapes of weather; days with 23 and 25 hours; hours that fall on the next day; the sample weather for every city; storage, including damaged files and starting over without losing one; every view model through loading, empty, loaded, failed and retry; dragging places into order; the two ways of making a cloud against each other; and text contrast for eight kinds of weather around the clock. Some put the real screens in a window, in every state and at the largest text size, to check what VoiceOver reads and can press, that the status bar goes with the sky under both phone settings, and where the page comes to rest. There are no UI tests that drag a finger.

## Licences

Hanken Grotesk is under the SIL Open Font License 1.1. The licence is in `Cirrus/Resources/Fonts` as `OFL-hankengrotesk.txt`. Keep it with the font if you redistribute it.

## Credits
**Developed by Bryl Lim**

Bryl is a full-stack engineer who builds modern web and mobile apps, currently focused on generative AI. He loves turning rough ideas into things people actually use.

[Website](https://bryllim.com) · [GitHub](https://github.com/bryllim) · [LinkedIn](https://linkedin.com/in/bryllim) · [X](https://x.com/bryllim_) · [Instagram](https://instagram.com/bryl.lim)
