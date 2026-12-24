import Foundation

/// One answer, kept for the charts and for undoing.
struct Review: Hashable, Codable, Sendable {
    var card: Card.ID
    var deck: Deck.ID
    var day: Day
    var grade: Grade
    /// Whether the card had never been seen before this answer. Counts towards the day's limit.
    var wasNew: Bool
    var seconds: Double
}

struct FacetSettings: Hashable, Codable, Sendable {
    var appearance = AppearanceChoice.system
    var hapticsEnabled = true
    /// The hour a new day begins.
    var rolloverHour = 4
    /// New cards offered per deck per day.
    var newPerDay = 12
}

enum AppearanceChoice: String, CaseIterable, Codable, Sendable {
    case system, light, dark
}

/// Everything Facet keeps, in one value.
struct Library: Hashable, Codable, Sendable {
    static let currentVersion = 1

    var version = Library.currentVersion
    var decks: [Deck] = []
    var reviews: [Review] = []
    var settings = FacetSettings()

    func deck(_ id: Deck.ID) -> Deck? { decks.first { $0.id == id } }

    /// New cards still allowed in a deck today.
    func newAllowance(for deck: Deck.ID, on today: Day) -> Int {
        let met = reviews.reversed().prefix { $0.day >= today }.count { $0.deck == deck && $0.wasNew && $0.day == today }
        return max(0, settings.newPerDay - met)
    }

    mutating func replace(_ card: Card, in deck: Deck.ID) throws {
        let d = try index(of: deck)
        guard let c = decks[d].cards.firstIndex(where: { $0.id == card.id }) else { throw RepositoryError.cardMissing }
        decks[d].cards[c] = card
    }

    func index(of deck: Deck.ID) throws -> Int {
        guard let index = decks.firstIndex(where: { $0.id == deck }) else { throw RepositoryError.deckMissing }
        return index
    }
}

/// Something taken out of the library, and where it was, so that it can be put back exactly.
enum Removed: Hashable, Sendable {
    case deck(Deck, at: Int)
    case card(Card, in: Deck.ID, at: Int)
}

extension Library {
    // Reviews stay when a deck or a card goes. The time was spent, and an undone deletion is then complete.

    mutating func removeDeck(_ id: Deck.ID) throws -> Removed {
        let index = try index(of: id)
        return .deck(decks.remove(at: index), at: index)
    }

    mutating func removeCard(_ id: Card.ID, from deck: Deck.ID) throws -> Removed {
        let d = try index(of: deck)
        guard let c = decks[d].cards.firstIndex(where: { $0.id == id }) else { throw RepositoryError.cardMissing }
        return .card(decks[d].cards.remove(at: c), in: deck, at: c)
    }

    mutating func restore(_ removed: Removed) throws {
        switch removed {
        case .deck(let deck, let place):
            guard !decks.contains(where: { $0.id == deck.id }) else { return }
            decks.insert(deck, at: min(place, decks.count))
        case .card(let card, let deck, let place):
            let d = try index(of: deck)
            guard !decks[d].cards.contains(where: { $0.id == card.id }) else { return }
            decks[d].cards.insert(card, at: min(place, decks[d].cards.count))
        }
    }

    /// Puts the decks in this order. Any made since the order was read stay at the end.
    mutating func arrange(_ order: [Deck.ID]) {
        decks = order.compactMap(deck) + decks.filter { !order.contains($0.id) }
    }
}
