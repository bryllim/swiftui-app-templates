# Facet

Flashcards with spaced repetition for iPhone. Each deck is a rough stone. As you learn its words, its faces are cut, until the whole deck is known and the stone is finished.

SwiftUI, Swift 6, iOS 17 and later. No packages, no network, no SF Symbols. The stones are not pictures: a small ray tracer in the `Lapidary` target follows light through them, on the graphics processor where there is one. UIKit is used where SwiftUI has no equivalent: the layers the graphics processor draws into (`StageView.swift`), haptics (`Haptics.swift`), and on iOS 18 and later a pan gesture that leaves vertical swipes to the page (`SidewaysDrag.swift`). On iOS 17 that gesture falls back to a SwiftUI drag.

| Home | Reviewing | Home, in the light appearance |
| --- | --- | --- |
| ![A half-cut stone on black, with 18 cards to review](Docs/home-dark.png) | ![A word and its meaning, with four grades along the bottom](Docs/study.png) | ![The same screen on white](Docs/home-light.png) |

| The end of a session | Progress | Decks |
| --- | --- | --- |
| ![The stone with its new faces](Docs/finish.png) | ![Words remembered, drawn as a ridge of cut rock](Docs/progress.png) | ![Five decks, each with its own stone](Docs/decks.png) |

## What it does

- **Home** shows one deck at a time, starting with the one losing the most. Drag the stone to turn it, swipe to change deck, or tap one of the small stones at the top.
- **Reviewing** has four ways to ask: see the word, choose its meaning from four, type it, or hear it. Whichever you use, you see the answer and then grade yourself. The app suggests a grade when you chose or typed. Each grade says when the card will come back. The last answer can be undone.
- **The end of a session** cuts the faces you earned.
- **A deck's page** lists its cards with search and filters. Add cards one at a time, or paste a list with tabs, commas, semicolons, dashes or equals signs between the columns.
- **Decks** can be made, renamed, reordered and given another cut. Deleting a deck or a card can be undone for a few seconds.
- **Progress** shows how many words you probably remember today, how that changed over the last thirty days, and how it would fall over the next thirty if you stopped. Below are the time you spent and the cards coming up.
- **Settings** cover new cards a day, the hour a new day begins, appearance and haptics.

## The character

Facet's mascot is the stone. It has no face. It shows how it is by how much light reaches it, how it sits, and whether it is whole. Every empty and error screen shows it. Its moods are in `Mood`, in `Views/Components/Mood.swift`.

| Mood | When |
| --- | --- |
| `rough` | Nothing learned yet: an empty library, a new deck, a deck with no known words |
| `waiting` | Something is loading, there is no progress to show yet, or a deck is not the one in front |
| `studying` | A deck in use, on Home, on its page and while reviewing |
| `brilliant` | Every word in the deck is known, or nothing is due today |
| `dull` | At least five cards are due and the oldest is a week late, or a pasted list has nothing usable in it |
| `split` | Something could not be opened, or a damaged library is about to be put aside: the stone is cleaved in two |

## Quickstart

1. Open `Facet.xcodeproj` in Xcode with an iOS 17 or later simulator.
2. Run the `Facet` scheme. The first launch has five sample decks with a few months of invented reviews.
3. To run on a phone, choose your team under Signing & Capabilities and change the bundle id.

`project.yml` is the source of the Xcode project. If you add or move files outside Xcode, run `xcodegen generate`. You don't need XcodeGen just to open and build.

To ship without the samples, change the seed in `AppEnvironment.live()` to `Library()`.

## How it is built

**A review is due on a date, not at a moment.** `Day` is a whole number of days with no time zone. `DayClock` is the only place that turns a moment into a `Day`, using the wall clock and the hour a new day begins. The learning steps, which are minutes long, are the exception and keep an exact time.

**View models hold state; views draw it.** Each screen's view model is `@MainActor @Observable`, owns one `LoadState`, takes its repository and clock through its initialiser, and doesn't import SwiftUI. Models are `Codable` and `Sendable` values.

**A stone at rest is a picture.** It is traced only while something about it changes. Then it is drawn once more with more samples and kept.

```mermaid
stateDiagram-v2
    [*] --> loading
    loading --> loaded: there is something to show
    loading --> empty: there is nothing yet
    loading --> failed: the library can't be read
    failed --> loading: Try again
    failed --> empty: Start with no decks, if the file is damaged
    empty --> loaded: a deck or card is added
    loaded --> loaded: something in the library changed
    loaded --> empty: the last one is deleted
```

`failed` covers three cases, and `LoadFailure` says what each one offers:

- **The phone wouldn't hand the file over.** This can pass, so the screen offers Try again.
- **The file is damaged.** Trying again won't help, so there is a second choice, Start with no decks. It asks once, then renames the damaged file to `library-unreadable-<time>.json` and begins an empty library beside it. The file is never deleted.
- **A newer Facet wrote the file.** It is left alone, and the screen says to update the app.

`startOver()` refuses anything but a damaged file, and reads it once more before moving it.

A failed save does not leave `loaded`. The screen keeps what it had and says what went wrong.

**A drag saves where it ended.** The closures of a gesture can go on seeing the view as it was before the finger moved. `HeldRow` and `CardThrow` therefore work out the result from the drag itself, and it is passed on when the finger lifts. `RowButton` keeps a sideways swipe across a wide row from counting as a tap.

```mermaid
stateDiagram-v2
    state "Question" as Question
    state "Answer" as Answer
    state "Finished" as Finished
    [*] --> Question
    Question --> Answer: turn the card, choose, or type
    Answer --> Question: grade it, and more are left
    Answer --> Finished: grade it, and it was the last
    Question --> Question: undo the last answer
    Finished --> Question: undo the last answer
```

### The stones

`Shot` describes a picture: the stone, how it is turned, and the room. Two tracers can draw it. `MetalTracer` compiles its shader from the Swift strings in `Shader.swift`, `ShaderStone.swift` and `ShaderPasses.swift` once, off the main thread. `Tracer` does the same work on the processor. It draws the first still until the shader is ready, and everything on a device without Metal. A test compares the two, so change both together.

If drawing takes too long, `Pace.swift` steps down to fewer samples and then fewer pixels while the stone moves. The still is always drawn in full.

### The scheduler

Long intervals follow FSRS-5, the Free Spaced Repetition Scheduler. For each card it keeps a stability (the days until the chance of remembering falls to nine in ten) and a difficulty. `Memory.swift` has the formulas and default weights, and `Scheduler.swift` has everything around them.

The 19 default weights and the formulas for remembering, intervals, difficulty and stability were read against the source of py-fsrs 4.1.1, and are the same. The two programs were not run side by side. The tests use numbers from a second program written from the same formulas and weights, which catches slips in the arithmetic.

Facet differs from py-fsrs, or adds to it, in these ways:

- Intervals have no random fuzz. They move by a few per cent, so that cards learned together don't stay together, but the amount depends on the card. The interval printed on a grade is the one you get.
- Stability never goes below 0.01 days or above 36,500.
- The steps before a card gets a date are Facet's own code. A new card is seen again after 1 and 10 minutes, and a forgotten one after 10. "Hard" on the last step waits half as long again.
- Only whole days count, by the hour your day ends. Two answers on the same one of those days use the same-day formula.
- No interval is longer than 365 days.
- A better grade always waits at least a day longer than a worse one, unless both reach that limit.

The weights are not fitted to your reviews. A word is known when its stability reaches 21 days, which is Facet's rule and not part of FSRS.

## Folders

| Folder | What is in it |
| --- | --- |
| `Facet/App` | Entry point, `AppEnvironment` (where everything is wired together), `Router`, debug launch arguments |
| `Facet/Models` | `Day`, `DayClock`, `Card`, `Deck`, `Library`, `Memory`, `Scheduler`, `MemoryCurve`, answer checking and list parsing |
| `Facet/Services` | `LibraryRepository`, its file and in-memory versions, sample decks, clock, voice, haptics |
| `Facet/ViewModels` | One per screen and sheet, undo, `LoadState`, and `Wording`, which turns dates and counts into words |
| `Facet/DesignSystem` | Colours, type, motion, metrics, icons, the SVG path parser |
| `Facet/Views/Components` | The stone and its turntable, the crown along the bottom, charts, sheets, forms, loading outlines |
| `Facet/Views/Screens` | One file per screen and sheet, each with previews |
| `Lapidary` | Cuts, rough stone, light, and both ray tracers. It knows nothing about cards |
| `FacetTests` | Unit tests |

## Make it yours

**Colours.** `DesignSystem/Palette.swift` has two palettes, `dark` and `light`, both neutral. Colour is only found inside a stone. The launch colour is separate, in `Assets.xcassets/LaunchGround`.

**Type.** `DesignSystem/Typography.swift` names every style. To swap a font, add the file to `Resources/Fonts`, list it under `UIAppFonts` in `project.yml`, and put its PostScript name in `Typeface`. A debug build stops at launch if a font didn't load.

**Icons.** `DesignSystem/Icon.swift` holds each icon as SVG path data. Paste the `d` attribute of a stroked icon as a new case.

**Cuts.** `Lapidary/Cut.swift` describes each cut as a list of planes, in the order they are earned. Add one there and to `StoneChoice.Cut`.

**Light.** `Lapidary/Studio.swift` hangs the lamps for the black room and the white room.

**Moods.** `Mood.swift` sets how much light each mood gets and how the stone sits.

**The scheduler.** The retention, learning steps and ceiling are properties at the top of `Scheduler`.

## Change where data is kept

Everything goes through the `LibraryRepository` protocol. The shipped one, `FileLibraryRepository`, keeps a single JSON file at `Application Support/Facet/library.json` and writes it atomically.

To use SwiftData, CloudKit or a server, write a type that conforms to the protocol and pass it to `AppEnvironment` in `AppEnvironment.live()`. Three things to keep:

- `update` receives a change, not a finished library. Apply it to the latest stored value, and store nothing if it throws.
- Send on `changes()` after every successful write. That is how open screens know to reload.
- Throw `unreadable` only for data that can never be read again. It is the one error that offers to start over.

## Launch arguments

Debug builds only. Set them in the scheme under Run, Arguments.

| Argument | Values |
| --- | --- |
| `-screen` | `home` `decks` `progress` `deck` `study` |
| `-sheet` | `settings` `new-deck` `edit-deck` `new-card` `edit-card` `paste` `start-over` (with `-state damaged`) `modes` (with `-screen study`) |
| `-state` | `loading` `empty` `loaded` `error` `damaged` |
| `-appearance` | `system` `light` `dark` |
| `-deck` | `0` Spanish, `1` Hiragana, `2` Italian, `3` Constellations, `4` Typography, or `bare` for a deck with no cards |
| `-now` | A local time such as `2026-12-24T09:41` |
| `-writes` | `fail`, so every save is refused |
| `-renderer` | `cpu`, to draw as a device without Metal would |
| `-side` | `question` `answer` `finish`, for `study` |
| `-mode` | `recall` `choose` `type` `listen`, for `study` |
| `-typed` | An answer already written, for `-mode type` |
| `-pasted` | `sample`, for `-sheet paste` |
| `-search` | Text to search for, for `deck` |
| `-filter` | `all` `new` `learning` `known` `difficult`, for `deck` |
| `-held` | `0` to `60`: the day being read on Progress |

`-state`, `-now`, `-writes` and `-deck bare` switch to an in-memory library, so they never touch saved data. The others act on the saved one. `error` recovers after four seconds, so Try again can be seen working. `damaged` stays damaged until you start with no decks.

## Accessibility

- Every gesture has a VoiceOver equivalent. On Home, swipe up or down to change deck. In Decks, rows have "Move up" and "Move down" actions while you arrange them. The ridge on Progress is read a day at a time.
- The stone itself is hidden from VoiceOver. What it shows, such as the share of words known, is said in words.
- Text follows Dynamic Type. At accessibility sizes the grades come after the answer instead of over it, and the page scrolls.
- With Reduce Motion on, movement becomes a short fade.
- A suggested grade, a missed letter and a chosen option are marked by more than brightness.

## Tests

Run them with Command-U, or:

```
xcodebuild test -project Facet.xcodeproj -scheme Facet -destination 'platform=iOS Simulator,name=<your simulator>'
```

They cover every view model through loading, empty, loaded, failed and retry; failed saves; the scheduler, daily limits and undo; the hour a day begins, across time zones and clock changes; saving and reopening the library, including damaged files and starting over without losing one; every drag that saves; checking typed answers and reading pasted lists; the geometry of the cuts; text contrast; and agreement between the two tracers. Some put the real screens in a window to check names, sizes and what VoiceOver can reach. There are no UI tests.

## Font licences

Figtree and Gloock are under the SIL Open Font License 1.1. The licences are in `Facet/Resources/Fonts` as `OFL-figtree.txt` and `OFL-gloock.txt`. Keep them with the fonts if you redistribute them.

## Credits
**Developed by Bryl Lim**

Bryl is a full-stack engineer who builds modern web and mobile apps, currently focused on generative AI. He loves turning rough ideas into things people actually use.

[Website](https://bryllim.com) · [GitHub](https://github.com/bryllim) · [LinkedIn](https://linkedin.com/in/bryllim) · [X](https://x.com/bryllim_) · [Instagram](https://instagram.com/bryl.lim)
