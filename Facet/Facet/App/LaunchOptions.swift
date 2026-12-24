#if DEBUG
import SwiftUI

/// The screen states a launch argument or a preview can ask for.
enum StagedState: String, CaseIterable, Sendable {
    case loading, empty, loaded, error, damaged
}

/// Debug launch arguments, so that any screen in any state is one launch away. The README lists them all:
/// `-screen study -mode type -deck 0 -state loaded -appearance light -now 2026-12-24T09:41`.
struct LaunchOptions {
    private var values: [String: String] = [:]

    init(arguments: [String]) {
        for (index, argument) in arguments.enumerated() where argument.hasPrefix("-") && index + 1 < arguments.count {
            values[String(argument.dropFirst())] = arguments[index + 1]
        }
    }

    /// `-renderer cpu` shows the stones as a device without Metal would.
    var usesMetal: Bool { values["renderer"] != "cpu" }

    var staging: RootView.Staging {
        var staging = RootView.Staging()
        staging.opening = StudyViewModel.Opening(rawValue: values["side"] ?? "") ?? .question
        staging.mode = StudyMode(rawValue: values["mode"] ?? "")
        staging.showsModes = values["sheet"] == "modes"
        staging.typed = values["typed"] ?? ""
        staging.pasted = values["pasted"] == "sample" ? Self.list : ""
        staging.search = values["search"] ?? ""
        staging.filter = CardFilter(rawValue: values["filter"] ?? "") ?? .all
        staging.held = values["held"].flatMap(Int.init).map { min(max($0, 0), 60) }
        return staging
    }

    /// Something to paste: a header with nothing beside it, a word the Spanish deck already has, and an example.
    static let list = "Verbs\ncantar\tto sing\nbailar\tto dance\thablar\nhablar\tto speak\nnadar\tto swim\tNado en el mar.\ncorrer\tto run\nllover\tto rain"

    private var time: any TimeSource {
        guard let text = values["now"] else { return SystemTime() }
        let parts = text.split(separator: "T")
        guard let day = parts.first.flatMap({ Day(isoString: String($0)) }) else { return SystemTime() }
        let clock = parts.dropFirst().first?.split(separator: ":").compactMap { Int($0) } ?? []
        return FixedTime(day, hour: clock.first ?? 9, minute: clock.dropFirst().first ?? 0)
    }

    /// Any staging argument switches to an in-memory library, so experiments never touch what is saved on the device.
    @MainActor
    func makeEnvironment() -> AppEnvironment {
        let isStaged = !Set(values.keys).isDisjoint(with: ["state", "now", "writes"]) || values["deck"] == "bare"
        let app = isStaged ? Self.stage(StagedState(rawValue: values["state"] ?? "") ?? .loaded, time: time, failsWrites: values["writes"] == "fail",
                                         hasBareDeck: values["deck"] == "bare") : .live()
        if let appearance = AppearanceChoice(rawValue: values["appearance"] ?? "") { app.root.stage(appearance) }
        return app
    }

    @MainActor
    static func stage(_ state: StagedState, time: any TimeSource, failsWrites: Bool = false, hasBareDeck: Bool = false) -> AppEnvironment {
        let clock = time.dayClock(rolloverHour: FacetSettings().rolloverHour)
        var library = state == .empty ? Library() : SampleLibrary.make(today: clock.day(at: time.now), clock: clock)
        if hasBareDeck { library.decks.append(SampleLibrary.bareDeck) }
        let behaviour: MockLibraryRepository.Behaviour = switch state {
        case .loading: .stalled
        case .error: .failingUntil(Date().addingTimeInterval(4))
        case .damaged: .damaged
        case .empty, .loaded: failsWrites ? .failingWrites : .normal
        }
        return AppEnvironment(repository: MockLibraryRepository(library, behaviour: behaviour), time: time)
    }

    @MainActor
    func route(_ app: AppEnvironment) {
        let index = Int(values["deck"] ?? "") ?? 0, route = values["deck"] == "bare" ? app.bareRoute : SampleLibrary.route(index)
        if values["deck"] != nil { app.home.focus = route.deck }
        switch values["screen"] {
        case "decks": app.router.tab = .decks
        case "progress": app.router.tab = .progress
        case "deck": (app.router.tab, app.router.deck) = (.decks, route)
        case "study": app.router.study = route
        default: break
        }
        switch values["sheet"] {
        case "settings": app.router.sheet = .settings
        case "new-deck": app.router.sheet = .newDeck
        case "edit-deck": app.router.sheet = .editDeck(route.deck)
        case "new-card": app.router.sheet = .newCard(route.deck)
        case "edit-card": app.router.sheet = .editCard(app.sampleCard, in: SampleLibrary.deckID(0))
        case "paste": app.router.sheet = .paste(route.deck)
        case "start-over": app.router.sheet = .startOver
        default: break
        }
    }
}

extension AppEnvironment {
    var sampleRoute: DeckRoute { SampleLibrary.route(0) }
    var finishedRoute: DeckRoute { SampleLibrary.route(3) }
    /// A deck that has just been made and has nothing in it.
    var bareRoute: DeckRoute { DeckRoute(deck: SampleLibrary.bareDeck.id, stone: SampleLibrary.bareDeck.stone) }
    var sampleCard: Card.ID { SampleLibrary.cardID(0, 0) }
}

private extension SampleLibrary {
    static let bareDeck = Deck(name: "Portuguese", language: "pt-BR", stone: StoneChoice(cut: .pear, seed: 31))

    static func route(_ index: Int) -> DeckRoute { DeckRoute(deck: deckID(index), stone: stone(index)) }
}

/// Dresses a screen for a preview: a staged environment, the palette and the ground.
struct PreviewStage<Content: View>: View {
    @State private var app: AppEnvironment
    private var scheme: ColorScheme
    private var content: (AppEnvironment) -> Content

    init(_ state: StagedState, scheme: ColorScheme = .dark, hasBareDeck: Bool = false, @ViewBuilder content: @escaping (AppEnvironment) -> Content) {
        _app = State(initialValue: LaunchOptions.stage(state, time: FixedTime(Day(2026, 12, 24), hour: 9), hasBareDeck: hasBareDeck))
        self.scheme = scheme
        self.content = content
    }

    var body: some View {
        content(app)
            .environment(app.router)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { (scheme == .dark ? Palette.dark : .light).ground.color.ignoresSafeArea() }
            .facetPalette()
            .preferredColorScheme(scheme)
    }
}
#endif
