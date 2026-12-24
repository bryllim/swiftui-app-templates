import Foundation
import Observation

/// What the form edits. Each schedule keeps its own setting so switching between
/// them and back loses nothing.
struct HabitDraft: Hashable, Sendable {
    enum Rhythm: String, CaseIterable, Identifiable, Sendable {
        case daily, chosen, weekly
        var id: String { rawValue }
    }

    var name = ""
    var part = DayPart.morning
    var rhythm = Rhythm.daily
    var weekdays: Set<Weekday> = [.monday, .wednesday, .friday]
    var timesPerWeek = 3
    var isCounted = false
    var amount = 8
    var unit = ""

    init(part: DayPart = .morning) {
        self.part = part
    }

    init(habit: Habit) {
        name = habit.name
        part = habit.part
        if let goal = habit.goal { (isCounted, amount, unit) = (true, goal.amount, goal.unit) }
        switch habit.schedule {
        case .daily: rhythm = .daily
        case .weekdays(let days): (rhythm, weekdays) = (.chosen, days)
        case .timesPerWeek(let times): (rhythm, timesPerWeek) = (.weekly, times)
        }
    }

    var schedule: Schedule {
        switch rhythm {
        case .daily: .daily
        case .chosen: .weekdays(weekdays).normalised
        case .weekly: .timesPerWeek(timesPerWeek)
        }
    }

    var goal: Goal? { isCounted ? Goal(amount: amount, unit: trimmedUnit) : nil }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var trimmedUnit: String { unit.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The first thing standing between the draft and saving it.
    var problem: HabitFormProblem? {
        if trimmedName.isEmpty { return .name }
        if !schedule.isValid { return .days }
        if isCounted, trimmedUnit.isEmpty { return .unit }
        return nil
    }
}

/// Why a habit was not saved. Each one is shown next to what puts it right.
enum HabitFormProblem: Hashable, Sendable {
    case name, days, unit
    /// Nothing is wrong with the draft. Storage refused it.
    case storage

    var message: String {
        switch self {
        case .name: "Give the habit a name first."
        case .days: "Choose at least one day."
        case .unit: "Say what you're counting."
        case .storage: "Lumen couldn't save this. Your changes are still here, so try again."
        }
    }
}

@MainActor
@Observable
final class HabitFormViewModel: ScreenModel {
    enum Mode: Hashable, Sendable { case create, edit(Habit.ID) }

    static let nameLimit = 60
    static let unitLimit = 16

    private(set) var mode: Mode
    /// `.empty` means the habit being edited no longer exists.
    private(set) var state: LoadState<HabitDraft> = .loading
    private(set) var firstWeekday = Weekday.monday
    private(set) var problem: HabitFormProblem?
    /// Goes up each time saving is refused, so a second try at the same thing is noticed too.
    private(set) var refusals = 0
    private(set) var isSaving = false
    /// The habit this form added, once it has.
    private(set) var createdID: Habit.ID?
    private var original: HabitDraft?

    let repository: any HabitRepository
    private let time: any TimeSource

    init(mode: Mode, repository: any HabitRepository, time: any TimeSource) {
        self.mode = mode
        self.repository = repository
        self.time = time
    }

    var isEditing: Bool { mode != .create }
    var hasChanges: Bool { state.value != original }

    /// Loads once. The form does not follow the change feed, because a reload
    /// would throw away what the user is typing.
    func load() async {
        do {
            let journal = try await repository.journal()
            firstWeekday = journal.settings.firstWeekday
            switch mode {
            case .create:
                begin(with: HabitDraft(part: Self.leastUsedPart(in: journal)))
            case .edit(let id):
                guard let habit = journal.habit(id) else {
                    state = .empty
                    return
                }
                begin(with: HabitDraft(habit: habit))
            }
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

    /// Offered when the habit being edited has gone: carry on with a new one.
    func startOver() async {
        mode = .create
        await retry()
    }

    func edit(_ change: (inout HabitDraft) -> Void) {
        guard case .loaded(var draft) = state else { return }
        change(&draft)
        if draft.name.count > Self.nameLimit { draft.name = String(draft.name.prefix(Self.nameLimit)) }
        if draft.unit.count > Self.unitLimit { draft.unit = String(draft.unit.prefix(Self.unitLimit)) }
        draft.amount = min(max(draft.amount, Goal.range.lowerBound), Goal.range.upperBound)
        state = .loaded(draft)
        // Clears a complaint as soon as it is dealt with, but never raises one mid-edit.
        if draft.problem != problem { problem = nil }
    }

    /// Returns true when the sheet can close.
    func save() async -> Bool {
        guard let draft = state.value, !isSaving else { return false }
        if let problem = draft.problem { return refuse(problem) }
        problem = nil
        isSaving = true
        defer { isSaving = false }
        do {
            let hour = try await repository.journal().settings.rolloverHour
            let moment = time.now
            let today = time.dayClock(rolloverHour: hour).day(at: moment)
            switch mode {
            case .create:
                let habit = Habit(name: draft.trimmedName, part: draft.part, goal: draft.goal,
                                  schedule: draft.schedule, startedOn: today)
                try await repository.add(habit)
                createdID = habit.id
            case .edit(let id):
                try await repository.update(id) { habit in
                    habit.name = draft.trimmedName
                    habit.part = draft.part
                    habit.setGoal(draft.goal, on: today, at: moment)
                    habit.reschedule(to: draft.schedule, from: today)
                }
            }
            return true
        } catch {
            return refuse(.storage)
        }
    }

    private func refuse(_ problem: HabitFormProblem) -> Bool {
        self.problem = problem
        refusals += 1
        return false
    }

    private func begin(with draft: HabitDraft) {
        original = draft
        state = .loaded(draft)
    }

    /// Suggests the time of day the user has the fewest habits in.
    private static func leastUsedPart(in journal: Journal) -> DayPart {
        let counts = Dictionary(grouping: journal.habits, by: \.part).mapValues(\.count)
        return DayPart.allCases.min { counts[$0, default: 0] < counts[$1, default: 0] } ?? .morning
    }
}
