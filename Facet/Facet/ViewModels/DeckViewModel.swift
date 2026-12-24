import Foundation
import Observation

struct CardRow: Identifiable, Hashable, Sendable {
    let id: Card.ID
    let front: String
    let back: String
    /// "New", "Due today", "In 3 days".
    let detail: String
    let strength: Double
}

/// A deck as its own page shows it.
struct DeckPage: Hashable, Sendable {
    let name: String
    let stone: StoneChoice
    let share: Double
    let condition: HomeDeck.Condition
    let detail: String
    /// What the button says, or nothing when there is nothing to do.
    let action: String?
    let counts: [CardFilter: Int]
}

/// One deck and the cards in it, narrowed by a filter and by what is being searched for.
@MainActor
@Observable
final class DeckViewModel: ScreenModel {
    private(set) var state = LoadState<DeckPage>.loading
    private(set) var rows: [CardRow] = []
    var filter = CardFilter.all { didSet { arrange() } }
    var search = "" { didSet { arrange() } }

    let deckID: Deck.ID
    let stone: StoneChoice
    let repository: any LibraryRepository
    private let time: any TimeSource
    private var cards: [Card] = []
    private var clock: DayClock
    private var today: Day

    /// - Parameter stone: known by whoever opens the page, so it can be drawn before the deck is read.
    init(deck: Deck.ID, stone: StoneChoice, repository: any LibraryRepository, time: any TimeSource) {
        (deckID, self.stone, self.repository, self.time) = (deck, stone, repository, time)
        let clock = time.dayClock(rolloverHour: FacetSettings().rolloverHour)
        (self.clock, today) = (clock, clock.day(at: time.now))
    }

    func load() async {
        do {
            let library = try await repository.library()
            guard let deck = library.deck(deckID) else { throw RepositoryError.deckMissing }
            clock = time.dayClock(rolloverHour: library.settings.rolloverHour)
            today = clock.day(at: time.now)
            cards = deck.cards
            arrange()
            guard !cards.isEmpty else { return state = .empty }
            let home = HomeDeck(deck, DeckToday(deck, in: library, today: today, clock: clock), on: today, secondsPerAnswer: library.secondsPerAnswer)
            state = .loaded(DeckPage(name: deck.name, stone: deck.stone, share: deck.share, condition: home.condition,
                                     detail: "\(deck.knownCount) of \(Wording.plural(cards.count, "word")) known",
                                     action: home.dueCount > 0 ? "Review \(home.dueCount)" : home.action,
                                     counts: Dictionary(uniqueKeysWithValues: CardFilter.allCases.map { filter in
                                         (filter, cards.count { $0.matches(filter) })
                                     })))
        } catch {
            state.fail(error)
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    func showAll() {
        (filter, search) = (.all, "")
    }

    /// Why the list is empty, when it is.
    var nothingFound: String {
        guard search.isEmpty else { return "No card here has “\(search)” in it." }
        return switch filter {
        case .all: "No cards."
        case .new: "Every card here has been met."
        case .learning: "Nothing is being learned just now."
        case .known: "No word here is known yet. That takes three weeks without a slip."
        case .difficult: "No card here has been hard to keep."
        }
    }

    private func arrange() {
        let text = search.trimmingCharacters(in: .whitespaces)
        rows = cards.filter { $0.matches(filter) && (text.isEmpty || $0.contains(text)) }.map { card in
            CardRow(id: card.id, front: card.front, back: card.back,
                    detail: card.dueDay(clock: clock).map { Wording.due($0 - today) } ?? "New", strength: card.strength)
        }
    }
}
