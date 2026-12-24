import Foundation
import Observation

/// A deck being made, or having its name or stone changed.
@MainActor
@Observable
final class DeckFormViewModel {
    /// A language words can be read aloud in.
    struct Language: Hashable, Sendable, Identifiable {
        var id: String
        var name: String
    }

    private(set) var state = LoadState<Deck?>.loading
    var name = ""
    var stone: StoneChoice
    var language: String?
    private(set) var problem: LoadFailure?

    let deckID: Deck.ID?
    private let repository: any LibraryRepository
    private var original: Deck?
    private var isSaving = false

    static let languages = [("es-ES", "Spanish"), ("fr-FR", "French"), ("de-DE", "German"), ("it-IT", "Italian"), ("pt-BR", "Portuguese"),
                            ("ja-JP", "Japanese"), ("ko-KR", "Korean"), ("zh-CN", "Chinese"), ("en-GB", "English")].map(Language.init)

    /// - Parameter deck: the deck to change, or nothing to make one.
    /// - Parameter seed: picks the rock a new deck starts from.
    init(deck: Deck.ID?, repository: any LibraryRepository, seed: UInt64) {
        (deckID, self.repository) = (deck, repository)
        stone = StoneChoice(cut: .round, seed: seed)
    }

    func load() async {
        guard state.value == nil else { return }
        do {
            let library = try await repository.library()
            guard let deckID else {
                // The cut used least so far, so that a shelf of decks is not all one shape.
                let used = library.decks.map(\.stone.cut)
                stone.cut = StoneChoice.Cut.allCases.min { a, b in used.count { $0 == a } < used.count { $0 == b } } ?? .round
                return state = .loaded(nil)
            }
            guard let deck = library.deck(deckID) else { return state = .empty }
            (name, stone, language, original) = (deck.name, deck.stone, deck.language, deck)
            state = .loaded(deck)
        } catch {
            state.fail(error)
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    private var tidyName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var canSave: Bool {
        guard !tidyName.isEmpty else { return false }
        guard let original else { return true }
        return tidyName != original.name || stone != original.stone || language != original.language
    }

    /// Returns the deck once it is saved.
    func save() async -> Deck? {
        guard canSave, !isSaving else { return nil }
        isSaving = true
        defer { isSaving = false }
        let (deckID, name, stone, language) = (deckID, tidyName, stone, language)
        do {
            let deck = try await repository.update { library -> Deck in
                guard let deckID else {
                    let deck = Deck(name: name, language: language, stone: stone)
                    library.decks.append(deck)
                    return deck
                }
                let index = try library.index(of: deckID)
                (library.decks[index].name, library.decks[index].stone, library.decks[index].language) = (name, stone, language)
                return library.decks[index]
            }
            problem = nil
            return deck
        } catch {
            problem = LoadFailure(error)
            return nil
        }
    }
}
