import Foundation
import Observation

@MainActor
@Observable
final class RoutineEditorViewModel {
    /// `empty` means the routine has no exercises yet, which is where a new one begins.
    private(set) var state: LoadState<[RoutineItem]> = .loading
    var name = ""
    var query = ""
    private(set) var library: [Exercise] = []
    private(set) var preferences = Preferences()
    private(set) var notice: String?
    private(set) var isSaving = false

    let routineID: Routine.ID?
    private var original: Routine?
    private let context: AppContext

    init(routineID: Routine.ID?, context: AppContext) {
        self.routineID = routineID
        self.context = context
    }

    var isNew: Bool { routineID == nil }
    var items: [RoutineItem] { state.value ?? [] }
    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var canSave: Bool { !trimmedName.isEmpty && !items.isEmpty && !isSaving }

    var hasChanges: Bool {
        guard let original else { return !trimmedName.isEmpty || !items.isEmpty }
        return original.name != trimmedName || original.items != items
    }

    /// Says what is missing instead of leaving a dead button to guess at.
    var missing: String? {
        if items.isEmpty { return "Add a lift first" }
        if trimmedName.isEmpty { return "Give it a name first" }
        return nil
    }

    func load() async {
        // Reloading over edits would throw them away.
        guard state.needsSkeleton else { return }
        state = .loading
        do {
            library = try await context.repository.exercises().sorted {
                $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
            preferences = try await context.repository.preferences()
            if let routineID {
                original = try await context.repository.routines().first { $0.id == routineID }
            }
            name = original?.name ?? ""
            show(original?.items ?? [])
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    private func show(_ items: [RoutineItem]) {
        state = items.isEmpty ? .empty : .loaded(items)
    }

    // MARK: Items

    func add(_ exercise: Exercise) {
        let kilograms: Double = switch exercise.equipment {
        case .barbell: 40
        case .dumbbell: 12
        case .kettlebell: 16
        case .machine: 40
        case .bodyweight: 0
        }
        let weight = LoadStepper.snap(Weight(kilograms, .kilograms), exercise: exercise, preferences: preferences)
        show(items + [RoutineItem(exercise: exercise, sets: 3, reps: 8, rest: preferences.restForNewLifts, startingWeight: weight)])
    }

    func remove(_ id: RoutineItem.ID) { show(items.filter { $0.id != id }) }

    func move(_ id: RoutineItem.ID, by offset: Int) {
        var items = items
        guard let from = items.firstIndex(where: { $0.id == id }) else { return }
        let to = min(max(from + offset, 0), items.count - 1)
        guard to != from else { return }
        items.insert(items.remove(at: from), at: to)
        show(items)
    }

    func changeSets(_ id: RoutineItem.ID, by steps: Int) {
        update(id) { $0.sets = Self.clamp($0.sets + steps, RoutineItem.setRange) }
    }

    func changeReps(_ id: RoutineItem.ID, by steps: Int) {
        update(id) { $0.reps = Self.clamp($0.reps + steps, RoutineItem.repRange) }
    }

    func changeRest(_ id: RoutineItem.ID, by steps: Int) {
        update(id) { $0.rest = Self.clamp($0.rest + Double(steps) * RoutineItem.restStep, RoutineItem.restRange) }
    }

    func changeWeight(_ id: RoutineItem.ID, by steps: Int) {
        update(id) { item in
            item.startingWeight = LoadStepper.nudge(item.startingWeight, by: steps, exercise: item.exercise,
                                                    preferences: preferences)
        }
    }

    private static func clamp<T: Comparable>(_ value: T, _ range: ClosedRange<T>) -> T {
        min(max(value, range.lowerBound), range.upperBound)
    }

    private func update(_ id: RoutineItem.ID, _ change: (inout RoutineItem) -> Void) {
        var items = items
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[index])
        show(items)
    }

    // MARK: Library

    var matches: [Exercise] {
        let query = query.trimmingCharacters(in: .whitespaces)
        return query.isEmpty ? library : library.filter { $0.name.localizedStandardContains(query) }
    }

    func isPlanned(_ exercise: Exercise) -> Bool { items.contains { $0.exercise.id == exercise.id } }

    /// "4 lifts, 15 sets, about 40 min", kept up to date while it is being built.
    var summary: String? { items.isEmpty ? nil : Routine(name: "", items: items).summary }

    /// The typed name, when nothing in the library is called exactly that.
    var newExerciseName: String? {
        let query = query.trimmingCharacters(in: .whitespaces)
        let taken = library.contains { $0.name.localizedCaseInsensitiveCompare(query) == .orderedSame }
        return query.isEmpty || taken ? nil : query
    }

    func createExercise(equipment: Equipment) async -> Bool {
        guard let name = newExerciseName else { return false }
        let exercise = Exercise.custom(named: name, equipment: equipment)
        do {
            try await context.repository.add(exercise)
            library.append(exercise)
            query = ""
            notice = nil
            add(exercise)
            return true
        } catch {
            notice = "Couldn’t save the new exercise. Try again."
            return false
        }
    }

    // MARK: Saving

    func save() async -> Bool {
        guard canSave else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            try await context.repository.save(Routine(id: routineID ?? UUID(), name: trimmedName, items: items))
            notice = nil
            return true
        } catch {
            notice = "Couldn’t save the session. Your changes are still here."
            return false
        }
    }

    func delete() async -> Bool {
        guard let routineID else { return true }
        do {
            try await context.repository.deleteRoutine(id: routineID)
            return true
        } catch {
            notice = "Couldn’t delete the session. Nothing was changed."
            return false
        }
    }
}
