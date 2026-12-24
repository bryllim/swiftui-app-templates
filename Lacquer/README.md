# Lacquer

A music player for iPhone, built round a shelf of translucent records. Pull one down and it is lowered onto the deck, the lamp comes on behind it, and the needle finds the groove. The eight records and the thirty-nine pieces on them are made by the app itself, as it runs: there are no pictures and no sound files in the project.

SwiftUI, Swift 6, iOS 17 and later. No packages, no network, no SF Symbols. UIKit is used in three places SwiftUI doesn't cover: haptics (`Haptics.swift`), a pan on iOS 18 and later that leaves vertical swipes to the page (`RecordPan.swift`), and noticing that a finger has swiped and not tapped (`TouchTrail.swift`).

| The shelf | The player | The shelf, in the light appearance |
| --- | --- | --- |
| ![Records standing in a row, the amber one facing you](Docs/home-dark.png) | ![A blue record on the deck with the arm across it](Docs/player.png) | ![The same shelf in a white room](Docs/home-light.png) |

| Mixes | Listening | The queue |
| --- | --- | --- |
| ![A record poured from the colours of six others](Docs/mixes.png) | ![A month of listening as a stack of thin discs](Docs/listening.png) | ![What plays next, with grips to reorder it](Docs/queue.png) |

## What it does

- **The shelf** is the home screen. Swipe to turn to another record, pull it down or press play to put it on, and scroll to read the sleeve: both sides with their track lengths, the notes, and the colour it is pressed in. The record that is playing leaves an empty sleeve behind. The same records are also a plain list you can search.
- **The player** is the deck. Swing the arm to go to another moment or another track, turn the record by hand and hear it, or push it aside for the next track. The line under the title is the recording's own loudness, and dragging along it seeks. There is 33 and 45, which plays faster and higher as a real deck would, and a sleep timer that can wait for the end of the track or of the side.
- **The rim** of the record stays along the bottom while you are elsewhere. Pull it up to go back.
- **The queue** is dragged into order by its grips. Swipe a track away and Undo appears. Shuffle deals everything out once before anything comes round again.
- **Mixes** are records of your own. The colour of each is poured from the records its tracks came from, by how long each one plays.
- **Listening** stacks the last thirty days as thin discs, every one the same number of minutes, so the height is the time.
- **Everywhere else**: lock screen and headphone controls, with a picture of the record that is on, phone calls, headphones being pulled out, and going back to the same second of the same track after a relaunch, with the needle up.

## The character

Lacquer's mascot is the record. It has no face: it shows how it is by where it stands, how it turns and how much light comes through it. Its moods are in `RecordMood`, drawn by `RecordMascot.swift`, and it is on every empty and error screen, at the end of the queue, and on the app icon.

| Mood | What it does | Where you meet it |
| --- | --- | --- |
| `sleeved` | Stands half out of a plain sleeve | An empty shelf, no mixes yet, a mix that has been deleted, starting a new library |
| `waiting` | Lies on the deck with the arm beside it | An empty deck, a sleep timer with nothing on, a paused track in the queue |
| `playing` | Turns under the needle with the lamp full on | The track that is on, at the top of the queue |
| `turning` | Is caught in the middle of a turn, with the needle up | A search that finds nothing |
| `finished` | The arm has gone home and the lamp is fading | The end of the queue, a month with no listening |
| `warped` | Has gently bent, and its light falls unevenly | Anything that failed to load, and a file that couldn't be moved |

## Quickstart

1. Open `Lacquer.xcodeproj` in Xcode with an iOS 17 or later simulator.
2. Run the `Lacquer` scheme. The first launch has a full shelf, three mixes and a month of listening. Nothing plays until you ask.
3. To run on a phone, choose your team under Signing & Capabilities and change the bundle id.

`project.yml` is the source of the Xcode project. If you add or move files outside Xcode, run `xcodegen generate`. You don't need XcodeGen just to open and build.

To ship without the sample mixes and listening, pass `Library()` instead of `SampleLibrary.make()` in `AppEnvironment.live()`.

## How it is built

Five ideas explain most of the code.

**The whole app is one room.** `RootView` keeps one floor, one lamp and one record on the deck. Screens change what is in the room. The player is not a page that slides in: `lift` goes from 0, where only the rim shows, to 1, where the deck fills the screen, and everything is placed from that number and `StageLayout`.

**Distance is time.** `SidePlan` lays the tracks of a side out as grooves, from the rim inwards. The arm shows where you are because its angle is worked out from that, and dropping it somewhere is seeking because the sum is done backwards. `Tonearm` is the geometry and `HandTurn` the arithmetic of a finger on the record.

**Records are printed once.** `Pressroom` works out a record's grooves, resin and reflections pixel by pixel, away from the main thread, into a few layers. After that the screen only turns and tints them, so a spinning record costs very little. They are written in the order the screen reads, so the system shows them without making copies, and only the last couple of records at the player's size are kept.

**The music is a score, and then a recording.** `Bandroom` writes each piece from a seed, a key, a tempo and a set of players, and plays it into a buffer in about a second. The same piece always comes out the same, sample for sample. Only the last three recordings are kept.

**The audio thread is never kept waiting.** `DeckPlayer` leaves instructions in `DeckLine`, and `Needle` follows them sample by sample. Lifting, lowering, seeking, changing speed and turning by hand are all fades or glides, which is why nothing clicks.

View models hold state and don't import SwiftUI. Each takes its repository, clock and player through its initialiser.

```mermaid
stateDiagram-v2
    [*] --> loading
    loading --> loaded: there is something to show
    loading --> empty: there is nothing yet
    loading --> failed: it can't be read
    failed --> loading: Try again
    failed --> loaded: Start a new library, if the file is damaged
    empty --> loaded: a mix is made, or the records are put back
    loaded --> empty: the last one is deleted
```

While a screen loads it shows its own outline, in the place and at the text size of what is coming. Nothing appears for the first 0.3 seconds, one slow pass of the lamp crosses the whole screen, and VoiceOver says it once. With Reduce Motion on the light stays still. The outlines are in `Skeleton.swift`.

`failed` covers three cases. Most failures pass, and trying again works. A damaged file never will, so every error then also offers a new library, after asking once. The damaged file is kept beside the new one as `library-damaged-<time>.json`. A file saved by a newer version is left alone, and the screen says to update. A save that fails leaves the screen as it is, with a notice where the change was made.

```mermaid
stateDiagram-v2
    [*] --> Empty
    Empty --> Playing: a record is pulled down
    Empty --> Waiting: relaunch, or the first track is queued
    Waiting --> Playing: play
    Playing --> Waiting: pause, a call, headphones out, sleep
    Playing --> Playing: next, previous, the arm is moved
    Playing --> Finished: the queue has ended
    Finished --> Playing: play begins the queue again
    Playing --> Failed: another app has the speaker
    Failed --> Playing: play again
```

## Folders

| Folder | What is in it |
| --- | --- |
| `Lacquer/App` | Entry point, `AppEnvironment` (where everything is wired together), `RootView`, sheets, debug launch arguments |
| `Lacquer/Models` | Albums, tracks, mixes, the queue, the side plan, the arm, hand turning, the listening month, `Library` |
| `Lacquer/Services` | `LibraryRepository` with its file and in-memory versions, `RecordPlayer` with its real and silent versions, recordings, lock screen, haptics, and the catalogue of records |
| `Lacquer/ViewModels` | Shelf, player, mixes, listening, undo |
| `Lacquer/DesignSystem` | Colours, type, motion, icons, the room, `StageLayout`, and `Record`, which draws the record, its label and the arm |
| `Lacquer/Views/Components` | The shelf, the deck and its gestures, the rim, the groove line, rows, sheets, outlines, buttons |
| `Lacquer/Views/Screens` | Screens and sheets, each with previews in every state |
| `Pressroom` | Renders records. A library of its own so that it is always optimised, even in a debug build |
| `Bandroom` | Composes and plays the music. Also its own library, for the same reason |
| `LacquerTests` | Unit tests |

## Make it yours

**Records.** Each is a few lines in `Services/Catalogue`: a title, notes, a pressing, a label and its tracks. A `Colourway` is a tint, how cloudy the resin is, and optionally a second colour for marbling. Add one to `Catalogue.albums` and it is on the shelf, playable, and in the search.

**Music.** `Band.swift` has the bands. A band is a set of players and how they behave. Each track adds a key, a tempo, chords for its two parts, a short motif and the order the parts come in. Everything else is composed from those, so changing the motif or the chords gives another piece in the same style.

**Your own recordings.** The app asks a `RecordPlayer` for everything it plays. To play files or a stream, write one that conforms and pass it to `AppEnvironment`. `groove(of:)` returns loudness from 0 to 1 along the track, for the line in the player.

**Colours.** `DesignSystem/Palette.swift` has two palettes, `day` and `night`, both neutral. All colour comes from records. The launch colour is separate, in `Assets.xcassets/LaunchGround`.

**Type.** `DesignSystem/Typography.swift` names every style. To swap the font, add the file to `Resources/Fonts`, list it under `UIAppFonts` in `project.yml`, and put its name in `Typeface`. A debug build stops at launch if the font didn't load.

**Icons.** `DesignSystem/Icon.swift` holds each as SVG path data on a 24-point grid.

**Layout.** `StageLayout.swift` is plain arithmetic for where the shelf, the deck and the words are. Drawing and gestures both read it, so change it there and they stay in step.

## Change where data is kept

Everything goes through the `LibraryRepository` protocol. The shipped one, `FileLibraryRepository`, keeps a single file, `library.json`, in Application Support. It writes atomically and never writes over a file it can't read.

To use SwiftData, CloudKit or a server, write a type that conforms and pass it to `AppEnvironment` in `AppEnvironment.live()`. Two things to keep:

- `update` receives an edit, not a finished library. Apply it to the latest stored value, one edit after another.
- `startOver()` must refuse unless what is stored is damaged beyond reading, and must keep what it puts aside.

## Launch arguments

Debug builds only. Set them in the scheme under Run, Arguments.

| Argument | Values |
| --- | --- |
| `-screen` | `shelf` `mixes` `listening` `list` `player` |
| `-state` | `loading` `empty` `error` `damaged` `loaded` |
| `-appearance` | `dark` `light` |
| `-album` | `0` to `7`: the record facing you, and on the deck if there is one |
| `-deck` | `none` `waiting` `playing` `finished` `failing` |
| `-track` | Which track of the record is on, from `0` |
| `-at` | Seconds into the track |
| `-sheet` | `queue` `sleep` `track` `mix` `pick` `newmix` `startover` |
| `-search` | Words already typed into the list's search |
| `-saving` | `failing`, so every save is refused |
| `-sound` | `off`: the real player, with its volume at nothing |

`-state`, `-deck`, `-sheet`, `-album`, `-saving` and `-screen player` use a library in memory, so nothing saved is touched. They also use a player that only keeps time and makes no sound, unless `-sound off` asks for the real one, muted. On its own, `-sound off` runs the app as shipped, with its saved library, in silence. An `error` recovers when you try again.

## Accessibility

- Every gesture has another way. With VoiceOver the shelf is adjustable, the deck has named actions for next, previous, and ten seconds either way, the groove line is adjustable, and rows in the queue and in mixes have Move up, Move down and Remove.
- Text follows Dynamic Type to the largest size. There the record gives up some of its room, times move under names, and a sheet's main button scrolls with the rest.
- With Reduce Motion on, records cross-fade and nothing swings, slides or sweeps.
- Secondary text is at least 4.5:1 in both appearances, and a test fails if it isn't.
- A finger that swipes across a row has not pressed it.

## Tests

Run them with Command-U, or:

```
xcodebuild test -project Lacquer.xcodeproj -scheme Lacquer -destination 'platform=iOS Simulator,name=<your simulator>'
```

They cover the queue, including that shuffle repeats nothing; the arm, the side plan and hand turning; every drag that saves something, through closures made before the finger moved; mixes, their colours and undo; saving, relaunching, older files, damaged files and starting over; interruptions, the lock screen and the sleep timer; every state and the way out of it; and the recordings: that a piece is the same every time, never clips, and never jumps when the needle is moved. Some put the whole app in a window and use it as VoiceOver would. None of them make a sound. There are no UI tests.

## Font licence

Bricolage Grotesque is under the SIL Open Font License 1.1. The licence is in `Lacquer/Resources/Fonts` as `OFL.txt`. Keep it with the font if you redistribute it.

## Credits
**Developed by Bryl Lim**

Bryl is a full-stack engineer who builds modern web and mobile apps, currently focused on generative AI. He loves turning rough ideas into things people actually use.

[Website](https://bryllim.com) · [GitHub](https://github.com/bryllim) · [LinkedIn](https://linkedin.com/in/bryllim) · [X](https://x.com/bryllim_) · [Instagram](https://instagram.com/bryl.lim)
