import Foundation
import Observation

/// Two columns of pasted text on their way to becoming cards.
@MainActor
@Observable
final class ImportViewModel {
    private(set) var state = LoadState<Deck>.loading
    var text = "" { didSet { read() } }
    private(set) var found = PastedCards("")
    private(set) var problem: LoadFailure?

    let deckID: Deck.ID
    private let repository: any LibraryRepository
    private var isSaving = false

    init(deck: Deck.ID, repository: any LibraryRepository) {
        (deckID, self.repository) = (deck, repository)
    }

    func load() async {
        guard state.value == nil else { return }
        do {
            guard let deck = try await repository.library().deck(deckID) else { return state = .empty }
            state = .loaded(deck)
            read()
        } catch {
            state.fail(error)
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    private func read() {
        found = PastedCards(text, existing: state.value?.cards.map(\.front) ?? [])
    }

    /// "Add 24 cards", or nothing while there are none.
    var action: String? { found.rows.isEmpty ? nil : "Add \(Wording.plural(found.rows.count, "card"))" }

    /// What will be left out, in a sentence.
    var leftOut: String? {
        let bare = found.skipped.count { $0.reason == .noMeaning }, repeated = found.skipped.count { $0.reason == .repeated }
        let parts = [bare > 0 ? "\(Wording.plural(bare, "line has", "lines have")) no meaning beside the word" : nil,
                     repeated > 0 ? "\(Wording.plural(repeated, "word is", "words are")) already here" : nil].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: ", and ") + ". \(found.skipped.count == 1 ? "It" : "They") will be left out."
    }

    /// Returns whether the cards were added.
    func add() async -> Bool {
        guard !found.rows.isEmpty, !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        let (deckID, rows) = (deckID, found.rows)
        do {
            try await repository.update { library in
                let deck = try library.index(of: deckID)
                library.decks[deck].cards += rows.map { Card(front: $0.front, back: $0.back, example: $0.example) }
            }
            problem = nil
            return true
        } catch {
            problem = LoadFailure(error)
            return false
        }
    }
}
