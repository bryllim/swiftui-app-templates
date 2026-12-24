# Pearl

A budget and spending app with one light in it. Everything is black or white until money is involved, and the light tells you how the month is going.

| | | |
|---|---|---|
| ![Home in dark, a month ahead of plan](Docs/home-dark.png) | ![Home in light](Docs/home-light.png) | ![Budgets, with one category at the top of the dial](Docs/budgets.png) |
| ![Typing an amount](Docs/entry.png) | ![A savings goal as a growing pearl](Docs/goal.png) | ![Before anything has been added](Docs/empty.png) |

- **Home** shows what is left this month, what today's share of it is, and the month so far as one line against the plan. Drag along the line to read any day. Categories and the next bills follow.
- **Budgets** is a thin ring with one segment for each category. Turn it, or tap a row, and the category at the top has its figure in the middle. The lit part of a segment is what is left.
- **Activity** is every entry by day, with the date held in the margin while its entries pass. Search by note, category or amount. Swipe a row to edit or delete it.
- **Month** opens from the month's name on Home. Each day is a pearl, larger the more was spent.
- **Goals** are pearls that grow a layer with every deposit, inside the outline of their full size.

Red appears in one case only: something is over its limit.

Swift 6, SwiftUI, iOS 17 and later, iPhone in portrait. One UIKit gesture, in `SidewaysDrag.swift`, lets sideways drags leave vertical swipes to the page on iOS 18 and later; iOS 17 gets a SwiftUI drag instead. No packages, no network, no SF Symbols, no Swift Charts, no shaders.

## The character

Pearl's mascot is the pearl. It has no face: it speaks through where its light stands. The light drifts as if it were breathing, and comes to your finger when you touch it. Every empty and error screen shows it, it rides the spending line on Home, and it grows as you save towards a goal. Its seven moods are listed under [How the light is made](#how-the-light-is-made).

## Quickstart

1. Open `Pearl.xcodeproj` in Xcode and choose the `Pearl` scheme.
2. Pick a simulator and run. The first launch writes a sample ledger built around today's date.
3. To run on a phone, set your team and your own bundle identifier.

The project file is generated from `project.yml` by [XcodeGen](https://github.com/yonaskolb/XcodeGen). You only need XcodeGen if you change `project.yml` or prefer to regenerate after adding files.

To ship without the sample ledger, change the seed in `Launch` (`Pearl/App/PearlApp.swift`) from `SeedLedger.make(...)` to `Ledger.blank()`.

## How the number works

```
everyday money = income - savings - bills paid - bills still to come
today's share  = (everyday money - spent before today) / days left, today included
left today     = today's share - spent today
```

- Income is the larger of what you planned and what arrived, so logging an expected payday changes nothing.
- Paying a bill at its planned price does not move the number. The money was already kept back.
- A refund is spread over the days left, and never counts as negative spending today.
- Shares round down to the smallest coin, so they never add up to more than there is.
- Money is an integer count of minor units. Currencies carry their own number of decimals: yen none, Kuwaiti dinar three. Changing currency relabels the figures and converts nothing.
- Dates are civil days with no time or time zone, so clock changes cannot move an entry.

The maths is in `Pearl/Models/MonthOutlook.swift`.

## Architecture

Views draw state and send intents. View models are `@MainActor @Observable`, own one `LoadState`, and never import SwiftUI. Models are pure values. Only the repository touches storage.

An edit takes one path. A view model sends a `LedgerChange` to the repository, which applies it to the ledger, saves it, and broadcasts the result. Every open screen works itself out again from that ledger, so no screen has to tell another that something changed.

### Every screen's states

```mermaid
stateDiagram-v2
    [*] --> loading
    loading --> loaded: ledger has something to show
    loading --> empty: nothing for this screen yet
    loading --> failed: could not be read
    failed --> loading: try again
    failed --> empty: start over, if the file is unreadable
    empty --> loaded: first edit arrives
    loaded --> loaded: later edits
    loaded --> empty: last item removed
```

In a form, `empty` means the thing being edited was removed. Starting over keeps the unreadable file beside the new one.

### A savings goal

```mermaid
stateDiagram-v2
    [*] --> looking
    looking --> moving: put money in, or take some out
    moving --> looking: cancel
    moving --> moving: not stored, amount kept
    moving --> looking: stored, the pearl grows
    moving --> finished: stored, and the target is reached
    finished --> [*]: done
```

## How the light is made

There are no image assets behind the pearl. `PearlLight` describes where the light stands and how strong it is, and `PearlMood` names the seven positions the app uses. The large pearl is drawn from layered gradients in a `Canvas`, so it can animate from one light to another. Small pearls, and the light behind Home, are worked out pixel by pixel away from the main thread, then kept.

| Mood | When |
|---|---|
| `bright` | On or ahead of plan |
| `even` | A little behind |
| `low` | Not much left |
| `over` | Past the limit: eclipsed, with a red edge |
| `waiting` | Nothing here yet |
| `lost` | Something could not be read |
| `whole` | A goal reached |

## Folders

```
Pearl/
  App/               Entry point, tabs and sheet routing, launch arguments, icon artwork
  Models/            Money, days, the ledger, and the sums made from it
  ViewModels/        One per screen or form, plus two protocols holding what they share
  Views/Screens/     Home, Budgets, Activity, Month and the sheets
  Views/Components/  The pearl, the line, the dial, the number pad, the sheet, rows and buttons
  DesignSystem/      Palette, light, type, motion, grain, icons, SVG path parser
  Services/          Repository protocol, file store, mock store, clock, sample ledger
  Resources/         Font, app icon, launch colour
PearlTests/          Swift Testing suites
Docs/                The screenshots above
```

## Make it yours

**Colours.** Edit `DesignSystem/Palette.swift`. Each `Tone` has a light and a dark value. If you change `ground`, change `LaunchBackground` in the asset catalog to match.

**Type.** Put your font file in `Resources/Fonts`, then change its name in `DesignSystem/Typography.swift`. If it does not load, a test fails. `TypeStyle` holds the named styles.

**Icons.** Draw on a 24-point grid with one round-ended 1.5-point stroke and no fills, then add a case and its SVG path data to `DesignSystem/Icon.swift`. The parser reads every SVG path command, relative or absolute. A test checks that each icon parses and fits the grid.

**The pearl.** Change the numbers in `PearlMood.light` to move the light, or the colour bands in `PearlShade.swift` to change the nacre. Run with `-screen pearl` to see every mood.

**App icon.** It is drawn in `App/IconArtwork.swift`. Run with `-renderIcon yes`, then copy `AppIcon.png` from the app's Documents folder into the asset catalog.

## Swap the data layer

The ledger is one JSON file at `Application Support/Pearl/ledger.json`, written by `FileLedgerRepository`. To use a database or a server, write a type that conforms to `LedgerRepository` (four methods) and pass it to `Launch` in `App/PearlApp.swift`. `LedgerChange` lists every possible edit. `Ledger.apply(_:)` already carries them out in memory, so a store that keeps whole ledgers has little left to do.

## Launch arguments

Debug builds only. Add them under Scheme, Run, Arguments.

| Argument | Values |
|---|---|
| `-screen` | `home` `budgets` `activity` `month` `add` `category` `newCategory` `bill` `goal` `savings` `reached` `plan` `pearl` |
| `-state` | `loading` `empty` `loaded` `failed` |
| `-scenario` | `steady` `tight` `over` `todayOver` |
| `-appearance` | `light` `dark` |
| `-width` | A width in points, such as `375`, to check small phones |
| `-reset` | `yes` deletes the saved ledger, so the sample is written again |
| `-renderIcon` | `yes` writes a new app icon to Documents |

With `-state` or `-scenario` the app runs on an in-memory ledger and saves nothing. Without them it uses the real file. The `failed` state fails once, so its retry works.

## Accessibility

- Text styles scale with Dynamic Type. Large figures, sheet titles, button titles and the number pad stop growing earlier, because they have no room.
- The spending line has an audio graph description, and the line, the dial and the due-day ruler can be stepped with VoiceOver's adjustable gesture.
- Rows have Edit and Delete as VoiceOver actions, so nothing depends on swiping. The escape gesture closes a sheet.
- With Reduce Motion on, movement becomes a crossfade and loading placeholders hold still.
- Going over is said in words as well as shown in red.

## Tests

Run them with Command-U. They cover each screen's load states and retry, saving and failed saves, the file store across a relaunch, a garbled file, the daily figure, rounding, currencies, dates across months, leap years and clock changes, the number pad, search, undo, finishing a goal, the dial, what VoiceOver can reach in rows that scroll or swipe, the path parser, and whether the font loads. There are no UI tests.

## Font

Hanken Grotesk is used under the SIL Open Font License 1.1. The licence is in `Pearl/Resources/Fonts`. Keep it with the font when you ship.

## Credits
**Developed by Bryl Lim**

Bryl is a full-stack engineer who builds modern web and mobile apps, currently focused on generative AI. He loves turning rough ideas into things people actually use.

[Website](https://bryllim.com) · [GitHub](https://github.com/bryllim) · [LinkedIn](https://linkedin.com/in/bryllim) · [X](https://x.com/bryllim_) · [Instagram](https://instagram.com/bryl.lim)
