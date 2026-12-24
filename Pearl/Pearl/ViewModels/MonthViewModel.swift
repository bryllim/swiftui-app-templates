import Foundation
import Observation

struct MonthSnapshot: Hashable, Sendable {
    let series: MonthSeries
    let pace: MonthPace
    let money: MoneyFormat
    let bills: [BillStatus]
    let isCurrentMonth: Bool
    let entriesByDay: [Day: [TransactionItem]]
}

@MainActor
@Observable
final class MonthViewModel: LedgerScreenModel {
    let repository: any LedgerRepository
    var state: LoadState<MonthSnapshot> = .loading
    private(set) var month: MonthKey
    /// The day being read.
    private(set) var selectedDay: Day
    private(set) var actionFailed = false

    private let clock: AppClock
    private var latest: Ledger?

    init(repository: any LedgerRepository, clock: AppClock) {
        self.repository = repository
        self.clock = clock
        month = clock.today.monthKey
        selectedDay = clock.today
    }

    func state(for ledger: Ledger) -> LoadState<MonthSnapshot> {
        latest = ledger
        guard !ledger.transactions.isEmpty else { return .empty }
        let today = clock.today
        let outlook = MonthOutlook(ledger: ledger, month: month, today: today)
        let series = MonthSeries(ledger: ledger, month: month, today: today)
        let everyday = ledger.transactions(in: month).filter(\.isEveryday)
        let isCurrent = month == today.monthKey
        return .loaded(MonthSnapshot(
            series: series,
            pace: isCurrent ? outlook.pace : Self.pace(ofPast: series),
            money: MoneyFormat(currency: ledger.currency),
            bills: BillStatus.all(in: ledger, month: month, today: today).filter { isCurrent || $0.isPaid },
            isCurrentMonth: isCurrent,
            entriesByDay: Dictionary(grouping: TransactionItem.items(everyday, in: ledger), by: \.transaction.day)
        ))
    }

    /// A finished month either ended with something left or it did not.
    private static func pace(ofPast series: MonthSeries) -> MonthPace {
        (series.points.last?.level ?? .zero).isNegative ? .over : .ahead
    }

    // MARK: Months

    var canGoForward: Bool { month < clock.today.monthKey }

    /// Months go back as far as the first thing recorded.
    var canGoBack: Bool {
        guard let first = latest?.transactions.map(\.day.monthKey).min() else { return false }
        return month > first
    }

    func goBack() { if canGoBack { show(month.adding(months: -1)) } }
    func goForward() { if canGoForward { show(month.adding(months: 1)) } }

    private func show(_ newMonth: MonthKey) {
        month = newMonth
        selectedDay = min(newMonth.last, clock.today)
        if let latest { state = state(for: latest) }
    }

    // MARK: Scrubbing

    /// Days that have not happened have nothing to show, so the line stops at today.
    func select(_ day: Day) {
        selectedDay = min(max(day, month.first), min(month.last, clock.today))
    }

    func step(_ days: Int) { select(selectedDay.adding(days: days)) }

    // MARK: Bills

    /// Records a bill as paid today, or takes the payment back.
    func togglePaid(_ status: BillStatus) async {
        actionFailed = false
        let change: LedgerChange
        if let payment = status.payment {
            change = .removeTransaction(payment.id)
        } else {
            change = .saveTransaction(Transaction(
                kind: .expense, amount: status.bill.amount, categoryID: nil, note: status.bill.name,
                day: clock.today, createdAt: clock.now(), billID: status.bill.id
            ))
        }
        do {
            try await repository.apply(change)
        } catch {
            actionFailed = true
        }
    }
}
