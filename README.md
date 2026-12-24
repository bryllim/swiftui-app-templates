# SwiftUI app templates

Ten native iPhone apps in SwiftUI, each a complete project with its own look, type and character. Open one, press Run, and it works with sample data.

| App | What it is | Type |
| --- | --- | --- |
| [Pearl](#pearl) | Budget tracker | Hanken Grotesk |
| [Lumen](#lumen) | Habit tracker | Figtree |
| [Klang](#klang) | Workout log and rest timer | The system font at its widest |
| [Vellum](#vellum) | Micro-journal | Literata and Figtree |
| [Slowgoods](#slowgoods) | Storefront | Instrument Sans |
| [Meridian](#meridian) | Trip planner | Barlow |
| [Basalt](#basalt) | Focus timer | The system font, compressed |
| [Cirrus](#cirrus) | Weather | Hanken Grotesk |
| [Lacquer](#lacquer) | Music player | Bricolage Grotesque |
| [Facet](#facet) | Flashcards with spaced repetition | Gloock and Figtree |

## Pearl

Budget tracker. It shows what is left to spend, today and this month. A single glowing line runs through a black or white screen, and a pearl rides it and grows with your savings.

| Home | Budgets | Home in light |
| --- | --- | --- |
| ![Pearl, home](Pearl/Docs/home-dark.png) | ![Pearl, budgets](Pearl/Docs/budgets.png) | ![Pearl, home in light](Pearl/Docs/home-light.png) |

[Read more about Pearl](Pearl/README.md)

## Lumen

Habit tracker. Each habit is a light. Hold it to mark the habit done, and the room gets brighter through the day, from cool morning to amber evening.

| Today | Holding a light | Today in light |
| --- | --- | --- |
| ![Lumen, today](Lumen/Docs/home-dark.png) | ![Lumen, holding a light](Lumen/Docs/hold.png) | ![Lumen, today in light](Lumen/Docs/home-light.png) |

[Read more about Lumen](Lumen/README.md)

## Klang

Workout log and rest timer. A machined steel weight heats up as you train and cools while you rest. Weight and reps are two large wheels.

| Today | Lifting | Today in light |
| --- | --- | --- |
| ![Klang, today](Klang/Docs/home-dark.png) | ![Klang, lifting](Klang/Docs/live.png) | ![Klang, today in light](Klang/Docs/home-light.png) |

[Read more about Klang](Klang/README.md)

## Vellum

Micro-journal. One small page at a time, each kept in a mood. Pages are translucent sheets over coloured light, and a drop of glass takes a shape for each mood.

| Home | Writing | Home in light |
| --- | --- | --- |
| ![Vellum, home](Vellum/Docs/home-dark.png) | ![Vellum, writing](Vellum/Docs/compose.png) | ![Vellum, home in light](Vellum/Docs/home-light.png) |

[Read more about Vellum](Vellum/README.md)

## Slowgoods

Storefront. Twenty-four household objects you can turn by hand, in every finish. The products are drawn on the phone, not photographed.

| Shop | A product | Shop in light |
| --- | --- | --- |
| ![Slowgoods, shop](Slowgoods/Docs/home-dark.png) | ![Slowgoods, a product](Slowgoods/Docs/product.png) | ![Slowgoods, shop in light](Slowgoods/Docs/home-light.png) |

[Read more about Slowgoods](Slowgoods/README.md)

## Meridian

Trip planner. The next trip is an instrument: a globe in a set of rings, with the flight lit across it. Each ring comes into line as you book, gather papers and pack.

| Now | The plan | Now in light |
| --- | --- | --- |
| ![Meridian, now](Meridian/Docs/home-dark.png) | ![Meridian, the plan](Meridian/Docs/plan.png) | ![Meridian, now in light](Meridian/Docs/home-light.png) |

[Read more about Meridian](Meridian/README.md)

## Basalt

Focus timer. A black stone lies in raked sand, and each minute you focus draws one more ring around it. Finished sessions become a garden.

| Setting a length | The garden | Setting a length in light |
| --- | --- | --- |
| ![Basalt, setting a length](Basalt/Docs/home-dark.png) | ![Basalt, the garden](Basalt/Docs/garden.png) | ![Basalt, setting a length in light](Basalt/Docs/home-light.png) |

[Read more about Basalt](Basalt/README.md)

## Cirrus

Weather. One cloud over the sea, under the real sun and moon of the place you choose. Drag sideways and the day goes by. The weather itself is sample data.

| Home at golden hour | A storm | Places |
| --- | --- | --- |
| ![Cirrus, home at golden hour](Cirrus/Docs/home-dark.png) | ![Cirrus, a storm](Cirrus/Docs/storm.png) | ![Cirrus, places](Cirrus/Docs/places.png) |

[Read more about Cirrus](Cirrus/README.md)

## Lacquer

Music player. A shelf of translucent coloured records and a deck with a working arm. The eight albums are made by the app as it runs, so there are no sound files.

| The shelf | The player | The shelf in light |
| --- | --- | --- |
| ![Lacquer, the shelf](Lacquer/Docs/home-dark.png) | ![Lacquer, the player](Lacquer/Docs/player.png) | ![Lacquer, the shelf in light](Lacquer/Docs/home-light.png) |

[Read more about Lacquer](Lacquer/README.md)

## Facet

Flashcards with spaced repetition. Each deck is a rough stone, and every word you learn cuts one more face into it. The stone is ray traced as you turn it.

| Home | Reviewing | Home in light |
| --- | --- | --- |
| ![Facet, home](Facet/Docs/home-dark.png) | ![Facet, reviewing](Facet/Docs/study.png) | ![Facet, home in light](Facet/Docs/home-light.png) |

[Read more about Facet](Facet/README.md)

## Run one

The apps target iOS 17.0 and need an Xcode with Swift 6. They were built and tested with Xcode 27.3 on an iOS 27.3 simulator. They have not been run on iOS 17 itself or on a physical phone yet. They have not been run on iOS 17 itself or on a physical phone yet.

1. Open `<App>/<App>.xcodeproj`.
2. Pick an iPhone simulator and press Run.

To run on a phone, choose your own team under Signing & Capabilities and change the bundle identifier.

## What they share

There is no shared code, so you can take one folder and leave the rest. All ten follow the same rules:

- SwiftUI with Swift 6 concurrency checking and no third-party packages.
- Views draw state and send intents. View models are `@Observable` and never import SwiftUI. Models are plain `Codable` values. Storage sits behind a protocol.
- Data lives on the phone. Nothing in the apps uses the network.
- Icons, characters, illustrations, charts, tab bars and sheets are drawn or built in the project.
- Screens have loading, empty, loaded and error states, and debug launch arguments that open them directly.
- Bundled fonts come with their Open Font License texts. Klang and Basalt use only the system font.

## Folder layout

```
<App>/
  <App>.xcodeproj     Ready to open
  project.yml         XcodeGen source for the project file
  README.md
  Docs/               Screenshots
  <App>/
    App/              Entry point and launch options
    Models/
    ViewModels/
    Views/Screens/
    Views/Components/
    DesignSystem/     Colours, type, motion, icons, character
    Services/         Storage, sample data, clock
    Resources/        Fonts and assets
  <App>Tests/
```

## Check one

```bash
tools/verify.sh Pearl <simulator-udid>
```

This does a clean build, runs the tests, and fails on any error, Swift warning, outside package, SF Symbol or screen without a preview. `xcrun simctl list devices` shows simulator ids.

## Licence

The code, artwork and screenshots are under the [MIT licence](LICENSE), so you can use them in your own apps, paid ones included. Keep the copyright notice with any copy of the source.

The bundled fonts are not covered by it. They belong to their authors and stay under the SIL Open Font License 1.1. Each licence text is next to its fonts, in `<App>/<App>/Resources/Fonts`.

## Credits

**Developed by Bryl Lim**

Bryl is a full-stack engineer who builds modern web and mobile apps, currently focused on generative AI. He loves turning rough ideas into things people actually use.

[Website](https://bryllim.com) · [GitHub](https://github.com/bryllim) · [LinkedIn](https://linkedin.com/in/bryllim) · [X](https://x.com/bryllim_) · [Instagram](https://instagram.com/bryl.lim)
