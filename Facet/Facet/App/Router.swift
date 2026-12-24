import Observation

enum AppTab: String, CaseIterable, Identifiable, Sendable {
    case home, decks, progress
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Review"
        case .decks: "Decks"
        case .progress: "Progress"
        }
    }
}

/// A deck asked for from somewhere else. Its stone is known already, so it can be drawn before the deck is read.
struct DeckRoute: Hashable, Identifiable, Sendable {
    var deck: Deck.ID
    var stone: StoneChoice
    var id: Deck.ID { deck }
}

enum SheetRoute: Hashable, Identifiable, Sendable {
    case newDeck
    case editDeck(Deck.ID)
    case newCard(Deck.ID)
    case editCard(Card.ID, in: Deck.ID)
    case paste(Deck.ID)
    case settings
    case startOver

    var id: Self { self }
}

/// What is on screen in front of what. Screens ask for destinations; `RootView` presents them.
@MainActor
@Observable
final class Router {
    var tab = AppTab.home
    var deck: DeckRoute?
    var study: DeckRoute?
    var sheet: SheetRoute?
}
