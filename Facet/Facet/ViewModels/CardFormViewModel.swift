import Foundation
import Observation

/// A card being written or changed.
@MainActor
@Observable
final class CardFormViewModel {
    struct Fields: Hashable, Sendable {
        var front = "", back = "", example = "", exampleMeaning = "", note = ""
    }

    private(set) var state = LoadState<Card?>.loading
    var fields = Fields()
    private(set) var problem: LoadFailure?
    /// "Answered 8 times, forgotten once. Due today."
    private(set) var history: String?
    /// Counts cards added since the form opened, which empties it for the next one.
    private(set) var added = 0

    let deckID: Deck.ID
    let cardID: Card.ID?
    private let repository: any LibraryRepository
    private let time: any TimeSource
    private var others: Set<String> = []
    private var original = Fields()
    private var isSaving = false

    /// - Parameter card: the card to change, or nothing to write a new one.
    init(deck: Deck.ID, card: Card.ID?, repository: any LibraryRepository, time: any TimeSource) {
        (deckID, cardID, self.repository, self.time) = (deck, card, repository, time)
    }

    func load() async {
        guard state.value == nil else { return }
        do {
            let library = try await repository.library()
            guard let deck = library.deck(deckID) else { return state = .empty }
            others = Set(deck.cards.filter { $0.id != cardID }.map { PastedCards.key($0.front) })
            guard let cardID else { return state = .loaded(nil) }
            guard let card = deck.cards.first(where: { $0.id == cardID }) else { return state = .empty }
            fields = Fields(front: card.front, back: card.back, example: card.example ?? "", exampleMeaning: card.exampleMeaning ?? "", note: card.note ?? "")
            original = fields
            let clock = time.dayClock(rolloverHour: library.settings.rolloverHour)
            history = Wording.history(card, today: clock.day(at: time.now), clock: clock)
            state = .loaded(card)
        } catch {
            state.fail(error)
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    var canSave: Bool { !tidy(fields.front).isEmpty && !tidy(fields.back).isEmpty && fields != original }

    /// Not forbidden, because two cards can share a word and mean different things.
    var warning: String? {
        others.contains(PastedCards.key(fields.front)) && !tidy(fields.front).isEmpty ? "“\(tidy(fields.front))” is already in this deck." : nil
    }

    /// Returns whether it was saved.
    func save() async -> Bool {
        guard canSave, !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        let (deckID, cardID, front, back) = (deckID, cardID, tidy(fields.front), tidy(fields.back))
        let (example, meaning, note) = (optional(fields.example), optional(fields.exampleMeaning), optional(fields.note))
        do {
            try await repository.update { library in
                let deck = try library.index(of: deckID)
                guard let cardID else {
                    library.decks[deck].cards.append(Card(front: front, back: back, example: example, exampleMeaning: meaning, note: note))
                    return
                }
                guard var card = library.decks[deck].cards.first(where: { $0.id == cardID }) else { throw RepositoryError.cardMissing }
                (card.front, card.back, card.example, card.exampleMeaning, card.note) = (front, back, example, meaning, note)
                try library.replace(card, in: deckID)
            }
            problem = nil
            if cardID == nil {
                others.insert(PastedCards.key(front))
                fields = Fields()
                added += 1
            }
            return true
        } catch {
            problem = LoadFailure(error)
            return false
        }
    }

    private func tidy(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func optional(_ text: String) -> String? { tidy(text).isEmpty ? nil : tidy(text) }
}
