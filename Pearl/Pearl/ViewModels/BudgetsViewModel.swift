import Foundation
import Observation

struct BudgetsSnapshot: Hashable, Sendable {
    let month: MonthKey
    let money: MoneyFormat
    let categories: [CategoryStatus]
    let goals: [Goal]
    /// How far through the month today is, to tell an even pace from a fast one.
    let monthProgress: Double
    /// Planned set-aside not yet dropped into a goal this month.
    let savingsWaiting: Money
    /// Everyday money the limits have not claimed. Negative when limits promise more than there is.
    let unassigned: Money

    var canAddCategory: Bool { categories.count < Category.maximumCount }
}

@MainActor
@Observable
final class BudgetsViewModel: LedgerScreenModel {
    let repository: any LedgerRepository
    var state: LoadState<BudgetsSnapshot> = .loading
    private let clock: AppClock

    init(repository: any LedgerRepository, clock: AppClock) {
        self.repository = repository
        self.clock = clock
    }

    func state(for ledger: Ledger) -> LoadState<BudgetsSnapshot> {
        let today = clock.today
        let month = today.monthKey
        let plan = ledger.plan(for: month)
        guard plan.limits.values.contains(where: { $0 > .zero }) || !ledger.goals.isEmpty else { return .empty }

        let outlook = MonthOutlook(ledger: ledger, month: month, today: today)
        let deposits = ledger.goals.flatMap(\.movements)
            .filter { $0.day.monthKey == month && !$0.amount.isNegative }
            .total(\.amount)
        return .loaded(BudgetsSnapshot(
            month: month,
            money: MoneyFormat(currency: ledger.currency),
            categories: CategoryStatus.all(in: ledger, month: month),
            goals: ledger.goals,
            monthProgress: Double(today.day) / Double(month.dayCount),
            savingsWaiting: max(plan.setAside - deposits, .zero),
            unassigned: outlook.everydayPool - plan.limits.values.total(\.self)
        ))
    }
}
