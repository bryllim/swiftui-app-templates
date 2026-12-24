# Slowgoods

A native SwiftUI storefront for well-made household objects: 24 products by nine fictional makers, shown one at a time on a white page, or in a black studio at night.

The product pictures are not photographs, and there are no image assets apart from the app icon. Each one is worked out on the phone from a profile and a material, by a small renderer that comes with the project. That is why every object can be turned by hand, in every finish, in both appearances.

| Shop | Shop, dark | Index |
| --- | --- | --- |
| ![One object to a page](Docs/home-light.png) | ![The same page in the black studio](Docs/home-dark.png) | ![One category, in two uneven columns](Docs/index.png) |

| Product | Bag | Empty bag |
| --- | --- | --- |
| ![A product on its own page](Docs/product.png) | ![The bag, set like a receipt](Docs/bag.png) | ![A steel ball at rest](Docs/empty.png) |

- Swift 6 language mode, SwiftUI, iOS 17 and later, iPhone portrait
- No third-party packages, no networking, no Metal, no SF Symbols, no stock sheets
- The makers, prices and orders are invented

## The character

The shop's mascot is a polished steel ball with a studio reflected in it. It has no face: it speaks through how it moves and how the light falls on it. Drag across it and the light follows. Every empty and error screen shows it, and it carries your order along its route. Its moods are in `BallMood`, drawn by `SteelBall.swift`.

| Mood | When |
| --- | --- |
| `resting` | At the top of the shop, still |
| `waiting` | Working on something: the lamps go slowly round it |
| `empty` | Nothing here: it rolls in from the side and stops |
| `dulled` | Something went wrong: off centre and clouded over |
| `split` | An order is placed: its light comes apart into colours |

## Quickstart

1. Open `Slowgoods.xcodeproj`, choose the `Slowgoods` scheme and an iPhone simulator, and run.
2. To run on a phone, set your own team and bundle identifier. No signing team is stored in the project.
3. The project file is generated from `project.yml`. If you add files, either add them in Xcode or run `xcodegen generate`.

The first launch puts two products in the bag, four in Saved, and three orders and a few searches in the history, so every screen has something to show. Pass `ShopFile()` instead of `.seeded()` in `SlowgoodsApp.swift` and it starts empty.

Discount codes to try: `SLOWLY` (10% off) and `FIRSTPOT` (€5 off, from €40).

## How a picture is made

`LatheStudio` is a separate target with no knowledge of the shop. It runs on the processor, in plain Swift, and is always compiled with optimisation, even in Debug builds, where it would otherwise be far too slow.

1. **A profile becomes a solid.** An object is a list of parts, in centimetres. A turned part is an outline spun round its axis, as on a lathe. A rod is a line with a thickness, for handles, spouts and legs. Both become triangles.
2. **The solid learns what it can see.** For every point, and for the table under it, the renderer works out how much of the room is hidden by the object itself. This gives soft shadows and dark hollows. It is the slow step, and it is done once for each shape.
3. **A material answers the light.** `Material` describes a surface: its colour, how rough it is, and its texture, such as the grain of oak, the speckle of stoneware or the weave of linen. The room is a white studio with a large soft light, or a black one with a hard light from the side. Each pixel looks up what its patch of surface reflects.
4. **The table is added.** Last come the shadow and a faint reflection, and the result is a `CGImage` with a clear background.

### Adding a product

1. Add a case to `ObjectForm` in `Models/ObjectForm.swift`.
2. Add a recipe to one of the `Props+….swift` files in `DesignSystem/Objects`, and return it from `prop(_:)` in `Props.swift`. The compiler points out what is missing.

   ```swift
   static func eggCup(_ main: Finish, _ accent: Finish) -> Prop {
       Prop([.turned([.flow(0, 0), .edge(2.4, 0, round: 0.2), .flow(1.0, 1.6), .edge(2.5, 5.0, round: 0.1), .flow(0, 3.2)], main.material)])
   }
   ```

   The numbers are pairs of distance from the axis and height. `.flow` passes smoothly through a point. `.edge` turns a corner there, rounded by the radius given. Every finish of a form must have the same parts in the same order, because they share one solid.
3. Add an entry to `Services/Seed`, with its variants. A finish is a case of `Finish`, and what it is made of is in `Finish+Material.swift`.

Two optional numbers in `Props.swift` help an object sit well: `displayYaw` is the angle it is first shown at, and `presence` is how much of a page it fills.

If you have real photographs, replace the inside of `ObjectView` and `TurntableView` with your images. Nothing else in the app draws a product.

### Caching

`Darkroom` takes the pictures, away from the main thread, and keeps them.

- Solids are kept for as long as the app runs, one for each shape.
- Finished pictures are kept in an `NSCache` of up to 160 MB, by product, finish, angle, light, size, studio and screen scale. One that is ready is shown in the same frame it is asked for. The system may empty the cache at any time; the pictures are simply taken again. Nothing is written to disk.
- There are two darkrooms. One serves pages and lists, the other whatever is under a finger, so turning an object never waits for a list.
- While an object turns, pictures are taken smaller and are not kept. The size adjusts to how quickly the phone manages. When it stops, one is taken at full size.

## Architecture

Strict MVVM, in four layers that only know about the one below.

- **Models** are plain values with the rules in them: money, pricing, stock limits, working days, the checkout machine. No SwiftUI, no storage.
- **Services** are protocols with a local implementation. `ShopRepository` is everything the app needs from the outside world. `PaymentProvider` is the place for payments.
- **ViewModels** are `@MainActor @Observable`, never import SwiftUI, and receive their repository through `init`. Each screen's data is one `LoadState`.
- **Views** draw state and pass intentions back. `AppModel` builds everything and keeps track of what is open. Screens never reach for it.

Decisions worth knowing:

- **Money is integer cents.** Shares and tax round half up, once, in `Money`.
- **The bag stores only choices** (which, how many, how delivered, which code). Names, prices and stock are looked up fresh, so an old bag cannot carry an old price to the till. If stock fell while the bag was put aside, quantities come down and the bag says so.
- **Changes show at once.** The bag and saved items change on screen in the same frame and save behind. If a save fails, the change is put back and a note explains.
- **An order cannot be placed twice.** The machine accepts `pay` only from the payment step, and every try at the same order carries the same `attempt` id. If a reply is lost and the customer tries again, the repository recognises the attempt and returns the first order. If they changed the address or delivery in between, the app first asks what became of that attempt. If it was placed, they are shown what was ordered and told that the change is not part of it. If not, the held money is released and the new details go out as a new attempt. If the shop still cannot be reached, nothing is sent.

### Loading

Every screen is always in exactly one of four states.

```mermaid
stateDiagram-v2
    [*] --> loading
    loading --> loaded: something came back
    loading --> empty: nothing there
    loading --> failed: ShopFault
    failed --> loading: Try again
    loaded --> loaded: reload in place
    loaded --> empty: last item removed
    empty --> loaded: undo, or something added
    loaded --> failed: reload failed
```

While a screen loads it shows its own layout, not a separate drawing of it. The same views are filled with the first-launch data and marked with `.standIn("Loading your bag")`, which sets `isStandIn` in the environment. Words then draw as bars, one for each line, and objects as pale outlines, in exactly the room the real ones will take. A slow band of light passes over them. VoiceOver hears only the label.

- An outline comes from the same solid and the same lens as the photograph (`LatheStudio/Silhouette.swift`), so one lies exactly over the other. It takes a few milliseconds and also holds a picture's place on a loaded page until the picture is ready.
- A product opened from the shop is already known, so its page waits with its own outline and name length.
- Your own data will have other lengths and counts. Change what is stood in with in `Views/Components/StandIn.swift`.
- When you add a view, put `.type` on each `Text`, not on a stack, and do not paint `.ground` inside it while `isStandIn` is true, or the light will show on the page behind.

### Checkout

`CheckoutMachine` is a value type. Events that do not belong to the current state return `false` and change nothing.

```mermaid
stateDiagram-v2
    [*] --> address
    address --> payment: submitAddress, when every field is valid
    payment --> address: editAddress
    payment --> placing: pay
    placing --> placed: succeed(order)
    placing --> payment: fail(fault), address and attempt kept
    placing --> placing: restart(attempt), when a changed order replaces one that never arrived
    placed --> [*]
```

## Taking real payments

The template never asks for, shows or stores a card number. The payment step is labelled as a demo and lets you choose whether the pretend bank approves or declines.

To take real money:

1. Write a type that conforms to `PaymentProvider` (`Services/PaymentProvider.swift`). For Apple Pay, `authorise` presents `PKPaymentAuthorizationController` and sends the token to your server. For a payment company, it presents their own form. Either way, return only a reference.
2. Honour `attempt`: asked twice with the same id, charge once. Most providers call this an idempotency key.
3. Implement `release`, which is called when the shop sold out after the money was held.
4. Pass your provider to `AppModel(repository:payment:)` in `SlowgoodsApp.swift`, and delete `DemoPayment` from `CheckoutScreen.swift` along with `demoOutcome` in `CheckoutViewModel`.

One case needs your server. If the connection drops after paying, the hold is kept, because the order may exist. If the customer then abandons checkout, only a server can see whether that hold matches an order and let it go.

## Swapping the data layer

Implement the eleven methods of `ShopRepository` against your back end and pass it to `AppModel`. No screen or view model changes. Three rules matter: `place` must return the first order again for an `attempt` it has already seen, `order(placedBy:)` must say truthfully whether there is one, and errors should be thrown as `ShopFault` so screens can explain them. Anything else is treated as a storage problem.

The bundled `LocalShopRepository` is an actor over one JSON file in Application Support (`Slowgoods/store.json`). It writes atomically. If the file cannot be read back, it is set aside as `store.damaged.json` rather than deleted.

Products live in `Services/Seed`. Tax, the free-delivery threshold and discount codes live in `Models/Pricing.swift`, the currency in `Models/Money.swift`, delivery methods in `Models/Delivery.swift`. Tax can be inside prices (the default, 21%) or added at the end. Working days are Monday to Friday; public holidays are not known to the app.

## Folders

```
LatheStudio/      The renderer: profiles, materials, light
Slowgoods/
  App/            Entry point, composition root and router, launch arguments
  Models/         Values and rules, no UI
  Services/       Repository and payment protocols, local versions, seed data
  ViewModels/     One for each screen, plus the bag and saved items, which live as long as the app
  Views/Screens/  Eight screens, each with previews of its four states
  Views/Components/
  DesignSystem/   Tones, type, motion, haptics, icons
    Objects/      A recipe for every product, and the darkroom
    Ball/         The steel ball
  Resources/      Font, app icon, launch colour
SlowgoodsTests/
```

## Making it yours

**Colour** is in `DesignSystem/Tone.swift`: a ground and a type colour, each with a light and a dark value, and quieter versions of the type colour at lower opacity. There is no accent colour. The contrast tests check them.

**Type** is in `DesignSystem/Typography.swift`. Everything is Instrument Sans. Styles scale with Dynamic Type up to a limit each. To change the font, add the file to `Resources/Fonts` and change the PostScript name in `Typeface`.

**Icons** are SVG path data on a 24-point grid in `DesignSystem/Icon.swift`, used only where a word will not fit. Paste a path to add one.

**Motion** is a handful of named animations in `DesignSystem/Motion.swift`.

**The steel ball** is the shop's mark. It turns while an order is being placed, rolls to a stop on an empty page, sits dull and off centre when something fails, and parts the light when an order is placed. It is the same renderer with one part, so to use your own mark, change `Prop+Ball.swift` and the app icon.

## Launch arguments

Debug builds only. Add them under Edit Scheme, Run, Arguments, or pass them to `xcrun simctl launch`.

| Argument | Values |
| --- | --- |
| `-screen` | `shop`, `product`, `search`, `saved`, `orders`, `order`, `bag`, `checkout` |
| `-state` | `normal`, `loading`, `slow`, `empty`, `error` |
| `-appearance` | `light`, `dark` |
| `-product`, `-variant` | ids from `Services/Seed`, such as `patience` and `celadon` |
| `-category` | `table`, `kitchen`, `light`, `room`, `cloth`, `upkeep` |
| `-query` | with `-screen search`: what to look for |
| `-filters` | with `-screen search`: `open` |
| `-step` | with `-screen checkout`: `payment`, `declined`, `placed` |
| `-reset` | `yes` goes back to the first-launch data |

`-state error` fails for four seconds and then recovers, so Try again can be seen working. Any state but `normal`, and any `-step`, runs on data in memory and leaves the real file alone.

## Accessibility

- Text follows Dynamic Type to the largest size. Rows stack when it is large, and pages give their room to the words before the picture.
- Text meets 4.5:1 in light and dark. Tests check it.
- A product can be turned with VoiceOver by swiping up or down. Quantities adjust the same way, and Remove is a named action. Pages close with the escape gesture, and whatever they cover is hidden.
- With Reduce Motion on, pages and pictures fade instead of moving, nothing flies to the bag or runs on after a turn, the ball is already at rest, and the light over a loading page stands still.

## Tests

`SlowgoodsTests` uses Swift Testing. It covers money and tax rounding, delivery thresholds, codes, stock limits, working days across weekends, months and clock changes, every checkout transition, double taps, lost replies with and without a change after them, declines and releases, a full relaunch round trip, a damaged file, recent searches, and every `LoadState` transition and retry for all eight screens. It also checks the font, contrast, icons, that a picture has nothing cut off at its edge, that every object stays in its frame at any angle and clear of its name, that every outline lies under its picture, and that the light over a loading page falls only on its shapes.

## Licences

Instrument Sans is used under the SIL Open Font License 1.1. The licence text is next to the font in `Slowgoods/Resources/Fonts`.

## Credits
**Developed by Bryl Lim**

Bryl is a full-stack engineer who builds modern web and mobile apps, currently focused on generative AI. He loves turning rough ideas into things people actually use.

[Website](https://bryllim.com) · [GitHub](https://github.com/bryllim) · [LinkedIn](https://linkedin.com/in/bryllim) · [X](https://x.com/bryllim_) · [Instagram](https://instagram.com/bryl.lim)
