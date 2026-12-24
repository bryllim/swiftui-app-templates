import Foundation
import Observation

struct ArrangeRow: Identifiable, Hashable, Sendable {
    let id: Habit.ID
    var name: String
    var part: DayPart
}

@MainActor
@Observable
final class ArrangeViewModel: ScreenModel {
    private(set) var state: LoadState<[ArrangeRow]> = .loading
    private(set) var notice: Notice?

    let repository: any HabitRepository

    init(repository: any HabitRepository) {
        self.repository = repository
    }

    func load() async {
        do {
            let rows = try await repository.journal().habits.map {
                ArrangeRow(id: $0.id, name: $0.name, part: $0.part)
            }
            state = rows.isEmpty ? .empty : .loaded(rows)
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    /// Moves a row on screen only. Called many times during a drag; `commit` saves the result.
    func move(_ id: Habit.ID, to index: Int) {
        guard case .loaded(var rows) = state, let from = rows.firstIndex(where: { $0.id == id }) else { return }
        let row = rows.remove(at: from)
        rows.insert(row, at: min(max(index, 0), rows.count))
        state = .loaded(rows)
    }

    func nudge(_ id: Habit.ID, by offset: Int) async {
        guard let index = state.value?.firstIndex(where: { $0.id == id }) else { return }
        move(id, to: index + offset)
        await commit()
    }

    func commit() async {
        guard let ids = state.value?.map(\.id) else { return }
        do {
            try await repository.reorder(ids)
        } catch {
            notice = Notice("The new order didn't save, so the old one is back.")
            await load()
        }
    }

    func dismissNotice() {
        notice = nil
    }
}
