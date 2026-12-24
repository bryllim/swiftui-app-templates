import Foundation
import Observation

/// Deletes decks and cards, and holds on to the last one for long enough to change your mind.
@MainActor
@Observable
final class UndoViewModel {
    struct Offer: Identifiable, Hashable, Sendable {
        var id: Int
        /// "Spanish verbs deleted".
        var title: String
    }

    private(set) var offer: Offer?
    /// Why the last deletion did not happen. Nothing was removed, so this belongs where it was asked for.
    private(set) var problem: LoadFailure?
    private let repository: any LibraryRepository
    private let patience: Duration
    private var last: Removed?
    private var count = 0
    private var expiry: Task<Void, Never>?

    init(repository: any LibraryRepository, patience: Duration = .seconds(8)) {
        (self.repository, self.patience) = (repository, patience)
    }

    func deleteDeck(_ id: Deck.ID) async -> Bool {
        await remove { try $0.removeDeck(id) }
    }

    func deleteCard(_ id: Card.ID, from deck: Deck.ID) async -> Bool {
        await remove { try $0.removeCard(id, from: deck) }
    }

    private func remove(_ change: @escaping @Sendable (inout Library) throws -> Removed) async -> Bool {
        do {
            let removed = try await repository.update(change)
            (last, problem) = (removed, nil)
            let name = switch removed {
            case .deck(let deck, _): deck.name
            case .card(let card, _, _): card.front
            }
            show("\(name) deleted")
            return true
        } catch {
            problem = LoadFailure(error)
            return false
        }
    }

    func undo() async {
        guard let last else { return }
        do {
            try await repository.update { try $0.restore(last) }
            self.last = nil
            dismiss()
        } catch {
            // Kept, so that it can be tried again.
            show(LoadFailure(error).title)
        }
    }

    /// The sheet it was about has closed.
    func forget() { problem = nil }

    func dismiss() {
        expiry?.cancel()
        offer = nil
    }

    private func show(_ title: String) {
        count += 1
        offer = Offer(id: count, title: title)
        expiry?.cancel()
        expiry = Task { [patience] in
            try? await Task.sleep(for: patience)
            if !Task.isCancelled { offer = nil }
        }
    }
}
