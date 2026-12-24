# Vellum

A micro-journal for iPhone, in SwiftUI. One small page at a time, about 280 letters, written in under a minute. Each page is kept in a mood, and each mood is a colour of light: pages are translucent sheets that the light comes through, and the character is a drop of glass that bends it.

Apart from the app icon there are no image files. The light, the glass, the sheets and the woven month are all drawn by code, and the glass is a small optical model that samples the same light you see behind it.

| | | |
|---|---|---|
| ![Home](Docs/home-light.png) | ![Home, dark](Docs/home-dark.png) | ![Writing](Docs/compose.png) |
| ![A month of small drops](Docs/month.png) | ![Patterns](Docs/patterns.png) | ![An empty journal](Docs/empty.png) |

**Pages** is home: the days as a pile of sheets that sink back as you scroll. Pull down past the top to start writing, and the sheet under your finger becomes the page. Pinch, or use the button at the top, to pull back to months, where every day is one small drop.
**Writing** is one page with nothing on it but the words. Choosing a mood means moving the glass through a field of six, and shape, colour and light change with it.
**Reading** sets a page as large as its length allows. Swipe to turn through the whole journal.
**Search** finds pages by word, mood or tag, and underlines what it found.
**Patterns** is the month as a woven band of light and one plain sentence about it. Draw a finger along the band to read it a day at a time.

## The character

Vellum's mascot is a drop of glass. It has no face: it speaks through its shape, how it hangs and how much light it holds. Each of the six moods gives it a different form, and it changes from one to the next like liquid. Every empty and error screen shows it. It is drawn by `GlassDrop.swift`.

| Poise | When |
| --- | --- |
| `mood` | Showing the mood of a page, a day or a month |
| `waiting` | Nothing here yet, or nothing chosen |
| `writing` | Round and clear, on the button that starts a page |
| `kept` | A page has just been saved |
| `dimmed` | Something went wrong: the light has gone out of it |

## Quickstart

1. Open `Vellum.xcodeproj` in Xcode (built and tested with 27.3) and choose an iPhone simulator.
2. Run the `Vellum` scheme. The first launch writes 40-odd sample pages, dated back from today.
3. To run on a phone, pick your team under Signing & Capabilities.

Requirements: iOS 17.0, Swift 6 language mode. No packages, no network access.

The project file is generated from `project.yml`. You only need [XcodeGen](https://github.com/yonaskolb/XcodeGen) if you would rather edit that than the project: run `xcodegen generate` afterwards.

To ship without the sample pages, remove the trailing closure from `Journal.live()` in `App/Journal.swift`.

## Architecture

Views draw state and send intents. View models hold state and never import SwiftUI. Models are plain values with the rules in them. View models see storage only as the `JournalRepository` protocol, handed in from `App/Journal.swift`, the single place where real implementations are chosen.

Every screen's view model owns one `LoadState`, so a screen can't be both loading and failed:

```mermaid
stateDiagram-v2
    [*] --> loading
    loading --> empty: nothing stored
    loading --> loaded: found something
    loading --> failed: couldn't read
    failed --> loading: Try again
    failed --> empty: Start a new journal, if the file is damaged
    empty --> loaded: first page kept
    loaded --> loaded: journal changed
    loaded --> empty: last page deleted
    loaded --> failed: a refresh couldn't read
```

`failed` covers three cases. A damaged journal can never be read, so Pages and Patterns also offer a new one, after asking once. A file the phone wouldn't hand over, or one saved by a newer Vellum, is never moved, and the new journal isn't offered. If a half-written page is still in the drafts, starting over leads to `loaded` with that page on top.

Repositories publish an `AsyncStream` of changes. Screens subscribe before their first read, then refresh in place, without going back through loading.

Writing a page:

```mermaid
stateDiagram-v2
    [*] --> Blank
    [*] --> Restored: a draft exists
    Blank --> Writing: first letter
    Restored --> Writing
    Writing --> Writing: every change is autosaved
    Writing --> ChoosingMood: Choose a mood
    ChoosingMood --> Writing
    Writing --> TooLong: more than 280 letters
    TooLong --> Writing: trimmed
    Writing --> Kept: Keep
    Writing --> Draft: closed, or the app was killed
    Writing --> ThrownAway: bin
    ThrownAway --> Draft: Undo
    Draft --> Restored: opened again
    Kept --> [*]
```

### How the light and glass are drawn

`AuraField` describes the light as a function of position: a ground with a few soft lights over it. `AuraScene` shows it as radial gradient layers. `GlassOptics` asks the same function what colour lies in any direction, which is how the glass bends a sky it never captures.

Drawing glass takes real work, so it is never done while nothing is changing:

- `GlassKiln` draws each piece once, off the main thread, and keeps the recent pictures. The key is a `GlassRecipe`: form, mood, light, place, appearance and size, rounded so that differences nobody could see share a picture. New glass appears at a small size first, then at full size.
- While glass changes shape, SwiftUI works out the forms in between and only the latest is drawn, at a reduced size. Forms it can't keep up with are skipped.
- Everything that moves by itself, the drifting light and the breathing glass, is a Core Animation animation. Core Animation runs those outside the app, so an app standing idle does almost no work.
- All of it stops when the screen is covered, when the app isn't in front, and under Reduce Motion (`EnvironmentValues.isAtRest`).

### Decisions worth knowing about

- **An entry's day is stored, not computed.** `LocalDay` is a year, month and day with no time zone, captured when the entry is written. Something written late on the 3rd in Lisbon stays on the 3rd when you land in Manila.
- **Drafts have no debounce.** Each change is offered to the store at once. While a write is in flight newer versions replace each other, so fast typing coalesces but nothing waits on a timer.
- **Length is counted in graphemes.** A flag or a family emoji costs one letter. Going over is allowed while writing, because cutting off a paste would destroy words, but the page can't be kept until it is trimmed.
- **Search folds** case, accents, width, and letters with no decomposition such as `ø`, `ł` and `ß`, and maps matches back to the original letters to underline them.
- **A journal file that can't be decoded is never overwritten.** The app shows the error state and leaves the file as it is. If the person starts a new journal, the old file stays beside it as `journal-unreadable-<time>.json`. Damaged drafts don't stop the journal from opening. They are kept the same way, as `drafts-unreadable-<time>.json`, when the next draft is saved.
- **Moods mix in OKLab, with a correction.** Opposite hues cancel to mud halfway. `Tone.blend` measures the colour lost and gives most of it back, lighter and towards rose.

## Folders

```
Vellum/
  App/                  Entry point, wiring (Journal), debug launch options
  Models/               Entry, Mood, LocalDay, Draft, PageRoom, search folding, Excerpt, Echo, Patterns, Weave
  ViewModels/           LoadState and one view model per screen, plus RootViewModel
  Views/Screens/        Root, Pages, Compose, Reader, Search, Patterns, StartOver
  Views/Components/     Sheets and the pile, mood pad, months, woven band, writing bar, undo...
  DesignSystem/         Palette, type, motion, icons, SVG path parser, layer hosting
  DesignSystem/Light/   Colours of light, the aura
  DesignSystem/Glass/   Form, optics, painter, kiln, and the GlassDrop view
  Services/             Repository protocol, file and mock versions, clock, sample pages
  Resources/            Fonts, asset catalogue, Info.plist
VellumTests/            Swift Testing suites
```

## Making it yours

**Colour.** The colours of each mood are in `DesignSystem/Light/MoodLight.swift`: four tones by day and four by night. Type, lines and buttons are neutral, in `DesignSystem/Palette.swift`. If you change `ground`, change `Assets.xcassets/LaunchGround` to match, or the launch screen will show a seam.

**Type.** Styles are named in `DesignSystem/Typography.swift`, each with a size, tracking, leading and the Dynamic Type style it scales with. To change a face, add the file to `Resources/Fonts`, list it under `UIAppFonts` in `project.yml`, and update `Typeface`. Debug builds stop at launch if a font didn't register. Literata's optical size axis follows the size actually drawn.

**Icons.** `Glyph` is an enum whose raw values are SVG path data on a 24-unit grid. Paste the `d` attribute of any path as a new case; `SVGPath` handles every command, including arcs.

**The glass.** A mood's shape is a `GlassForm`: width, height, fullness, hang, lobes, fold and a few more, in `DesignSystem/Glass/GlassForm.swift`. Forms are plain numbers, so anything you invent will morph into everything else. To add a mood, add a case to `Mood` with a name and a place, a form, and its two sets of light.

**Motion.** The springs are in `DesignSystem/Motion.swift`: quick, settle, glass and light.

**The app icon** is two 1024-pixel images, light and dark, in `Assets.xcassets/AppIcon.appiconset`. iOS 17 uses the light one.

## Swapping the data layer

Conform to `JournalRepository` (seven methods and a change stream) and return your type from `Journal.live()`. Throw `JournalFailure` so the screens can explain what happened; anything else is shown as a journal that couldn't be read this time. Only `.unreadable` offers a new one.

The version provided, `FileJournalRepository`, is an actor that keeps `journal.json` and `drafts.json` in Application Support, written atomically and encrypted while the phone is locked. `MockJournalRepository` can be told to stall, be slow, fail, or fail and then recover.

## Launch arguments

Debug builds only. Add them to the scheme, or pass them to `simctl launch`:

```
xcrun simctl launch booted com.bryllim.templates.vellum -screen patterns -state empty -appearance dark
```

| Argument | Values |
|---|---|
| `-screen` | `pages`, `month`, `patterns`, `compose`, `reader`, `search` |
| `-state` | `loading`, `empty`, `populated`, `error` |
| `-appearance` | `light`, `dark` |
| `-tray` | `mood`, `tags` (with `-screen compose`) |

`-state` uses a journal held in memory, so it never touches real data. `error` recovers four seconds after launch, so you can see Try again work. Start a new journal works too, for as long as the error is on screen. Without `-state` the app uses its own saved journal. The launch screen belongs to iOS and follows the system's appearance, not `-appearance`.

## Accessibility

- Type scales with Dynamic Type; the largest styles have a ceiling. Navigation, dates on the band and the names in the mood field stop growing earlier, because they have to fit together.
- At accessibility sizes, the question above a page folds away to one word once writing starts, so there is room to write.
- Bold Text makes Literata heavier through its weight axis.
- Reduce Motion stops everything that moves by itself and replaces springs, haze and the opening page with short fades.
- Mood is never colour alone. Each has its own shape of glass, and its name is written or spoken.
- The mood field and the woven band are adjustable elements: swipe up or down to step through moods or days.
- Sheets speak the day, the mood and the whole page, and have Edit and Delete actions. So do search results.
- Screens that are covered are hidden from VoiceOver, and the escape gesture closes whatever is on top.

## Tests

Run them with `Cmd-U`. They cover the load states and retry for each screen, drafts and entries surviving a relaunch, starting over without losing a damaged file, undo, days across time zones, clock changes and leap years, grapheme counting, search folding and excerpts, the pattern sums and the weave, mixing of light, the glass pictures and their cache, the pile, the SVG parser, and that the fonts load.

## Font licences

Literata and Figtree are both under the SIL Open Font License 1.1. The licences are in `Vellum/Resources/Fonts/OFL-literata.txt` and `OFL-figtree.txt`; keep them with the fonts.

## Credits

**Developed by Bryl Lim**

Bryl is a full-stack engineer who builds modern web and mobile apps, currently focused on generative AI. He loves turning rough ideas into things people actually use.

[Website](https://bryllim.com) · [GitHub](https://github.com/bryllim) · [LinkedIn](https://linkedin.com/in/bryllim) · [X](https://x.com/bryllim_) · [Instagram](https://instagram.com/bryl.lim)
