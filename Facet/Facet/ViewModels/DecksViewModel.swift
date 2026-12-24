import Foundation
import Observation

struct DeckRow: Identifiable, Hashable, Sendable {
    let id: Deck.ID
    let name: String
    let detail: String
    let due: Int
    let stone: StoneChoice
    let share: Double
}

/// Every deck, in the order they have been put in.
@MainActor
@Observable
final class DecksViewModel: ScreenModel {
    private(set) var state = LoadState<[DeckRow]>.loading
    private(set) var problem: LoadFailure?
    let repository: any LibraryRepository
    private let time: any TimeSource

    init(repository: any LibraryRepository, time: any TimeSource) {
        self.repository = repository
        self.time = time
    }

    func load() async {
        do {
            let library = try await repository.library()
            let clock = time.dayClock(rolloverHour: library.settings.rolloverHour), today = clock.day(at: time.now)
            let rows = library.decks.map { deck in
                DeckRow(id: deck.id, name: deck.name, detail: "\(deck.knownCount) of \(deck.cards.count) known",
                        due: DeckToday(deck, in: library, today: today, clock: clock).due.count, stone: deck.stone, share: deck.share)
            }
            state = rows.isEmpty ? .empty : .loaded(rows)
        } catch {
            state.fail(error)
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    /// Moves a row while it is being dragged. Nothing is saved until it is dropped.
    func move(_ id: Deck.ID, to place: Int) {
        guard var rows = state.value, let from = rows.firstIndex(where: { $0.id == id }), rows.indices.contains(place) else { return }
        rows.insert(rows.remove(at: from), at: place)
        state = .loaded(rows)
    }

    /// Puts a row down where it was let go and keeps the order.
    func drop(_ id: Deck.ID, at place: Int) async {
        move(id, to: place)
        await saveOrder()
    }

    private func saveOrder() async {
        guard let order = state.value?.map(\.id) else { return }
        do {
            try await repository.update { $0.arrange(order) }
            problem = nil
        } catch {
            await load()
            problem = LoadFailure(error)
        }
    }

    /// One place up or down, for those who cannot drag.
    func nudge(_ id: Deck.ID, by step: Int) async {
        guard let from = state.value?.firstIndex(where: { $0.id == id }) else { return }
        await drop(id, at: from + step)
    }
}
