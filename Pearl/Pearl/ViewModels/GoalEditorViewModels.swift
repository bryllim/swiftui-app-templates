import Foundation
import Observation

struct GoalEditorContext: Hashable, Sendable {
    let money: MoneyFormat
    let saved: Money
}

/// Names a goal and sets how much it needs.
@MainActor
@Observable
final class GoalEditorViewModel: EditorModel {
    let repository: any LedgerRepository
    let editingID: UUID?
    var state: LoadState<GoalEditorContext> = .loading
    var saveFailed = false
    var isSaving = false

    var name = ""
    var entry = AmountEntry(currency: .usd)
    private var goal: Goal?

    init(repository: any LedgerRepository, editing id: UUID? = nil) {
        self.repository = repository
        editingID = id
    }

    var isEditing: Bool { editingID != nil }
    var canSave: Bool { !name.trimmed.isEmpty && !entry.isZero && state.value != nil }

    func state(for ledger: Ledger) -> LoadState<GoalEditorContext> {
        entry = AmountEntry(currency: ledger.currency)
        if let editingID {
            guard let found = ledger.goal(editingID) else { return .empty }
            goal = found
            name = found.name
            entry = AmountEntry(currency: ledger.currency, amount: found.target)
        }
        return .loaded(GoalEditorContext(money: MoneyFormat(currency: ledger.currency), saved: goal?.saved ?? .zero))
    }

    func save() async -> Bool {
        await saveOnce(write)
    }

    private func write() async -> Bool {
        guard canSave else { return false }
        var edited = goal ?? Goal(name: "", target: .zero)
        edited.name = name.trimmed
        edited.target = entry.total
        return await store(.saveGoal(edited))
    }

    func delete() async -> Bool {
        guard let goal else { return false }
        return await store(.removeGoal(goal.id))
    }
}

struct SavingsContext: Hashable, Sendable {
    let money: MoneyFormat
    let goal: Goal
    /// Set aside in this month's plan and not yet in any goal.
    let waiting: Money
}

/// Moves money into a goal, or back out of it.
@MainActor
@Observable
final class SavingsViewModel: EditorModel {
    enum Direction: Hashable, Sendable { case putIn, takeOut }

    /// What the sheet is for right now.
    enum Stage: Hashable, Sendable {
        /// Reading how far along it is.
        case looking
        case moving
        /// The deposit that reached the target has just gone in.
        case finished
    }

    let repository: any LedgerRepository
    let goalID: UUID
    var state: LoadState<SavingsContext> = .loading
    var saveFailed = false
    var isSaving = false

    private(set) var stage = Stage.looking
    private(set) var direction = Direction.putIn
    var entry = AmountEntry(currency: .usd)
    private let clock: AppClock

    init(repository: any LedgerRepository, clock: AppClock, goalID: UUID) {
        self.repository = repository
        self.clock = clock
        self.goalID = goalID
    }

    func state(for ledger: Ledger) -> LoadState<SavingsContext> {
        guard let goal = ledger.goal(goalID) else { return .empty }
        entry = AmountEntry(currency: ledger.currency)
        let month = clock.today.monthKey
        let deposits = ledger.goals.flatMap(\.movements)
            .filter { $0.day.monthKey == month && !$0.amount.isNegative }
            .total(\.amount)
        return .loaded(SavingsContext(
            money: MoneyFormat(currency: ledger.currency),
            goal: goal,
            waiting: max(ledger.plan(for: month).setAside - deposits, .zero)
        ))
    }

    func begin(_ direction: Direction) {
        self.direction = direction
        entry.press(.clear)
        stage = .moving
    }

    func stopMoving() {
        entry.press(.clear)
        saveFailed = false
        stage = .looking
    }

    /// How far along the goal would be with what has been typed.
    var nextProgress: Double {
        guard let goal = state.value?.goal else { return 0 }
        guard stage == .moving else { return goal.progress }
        let change = direction == .putIn ? entry.total : -entry.total
        return min(max((goal.saved + change).fraction(of: goal.target), 0), 1)
    }

    /// A goal cannot give back more than it holds.
    var isTakingTooMuch: Bool {
        guard direction == .takeOut, let goal = state.value?.goal else { return false }
        return entry.total > goal.saved
    }

    /// The part of a deposit the month did not plan for, which comes out of everyday money.
    var fromEveryday: Money {
        guard direction == .putIn, let context = state.value else { return .zero }
        return max(entry.total - context.waiting, .zero)
    }

    var canSave: Bool { !entry.isZero && !isTakingTooMuch && state.value != nil }

    /// Stays on the goal afterwards, so the pearl can be seen to grow.
    func save() async -> Bool {
        let wasReached = state.value?.goal.isReached ?? false
        guard await saveOnce(write) else { return false }
        await load()
        isSaving = false
        let isReached = state.value?.goal.isReached ?? false
        stage = isReached && !wasReached ? .finished : .looking
        return true
    }

    private func write() async -> Bool {
        guard canSave else { return false }
        let amount = direction == .putIn ? entry.total : -entry.total
        return await store(.moveSavings(goal: goalID, Goal.Movement(amount: amount, day: clock.today)))
    }
}
