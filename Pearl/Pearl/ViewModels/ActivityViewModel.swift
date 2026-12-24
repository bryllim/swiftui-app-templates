import Foundation
import Observation

struct ActivitySnapshot: Hashable, Sendable {
    struct DayGroup: Identifiable, Hashable, Sendable {
        let day: Day
        let items: [TransactionItem]
        /// Net spending, bills included. Negative when more came back than went out.
        let spent: Money
        var id: Day { day }
    }

    struct MonthGroup: Identifiable, Hashable, Sendable {
        let month: MonthKey
        let days: [DayGroup]
        var spent: Money { days.total(\.spent) }
        var id: MonthKey { month }
    }

    let money: MoneyFormat
    let months: [MonthGroup]
    let matchCount: Int
}

@MainActor
@Observable
final class ActivityViewModel: LedgerScreenModel {
    enum Filter: String, CaseIterable, Identifiable, Sendable {
        case all = "All", spending = "Spent", income = "Income", refunds = "Refunds"
        var id: Self { self }
    }

    let repository: any LedgerRepository
    var state: LoadState<ActivitySnapshot> = .loading
    var query = "" { didSet { if query != oldValue { refresh() } } }
    var filter = Filter.all { didSet { if filter != oldValue { refresh() } } }
    private(set) var actionFailed = false

    private let clock: AppClock
    private var latest: Ledger?

    init(repository: any LedgerRepository, clock: AppClock) {
        self.repository = repository
        self.clock = clock
    }

    var today: Day { clock.today }
    var isNarrowed: Bool { filter != .all || !trimmedQuery.isEmpty }

    func clearSearch() {
        query = ""
        filter = .all
    }

    func state(for ledger: Ledger) -> LoadState<ActivitySnapshot> {
        latest = ledger
        guard !ledger.transactions.isEmpty else { return .empty }
        let money = MoneyFormat(currency: ledger.currency)
        let items = TransactionItem.items(ledger.transactions, in: ledger).filter { matches($0, money: money) }
        let days = Dictionary(grouping: items, by: \.transaction.day)
            .map { day, items in
                ActivitySnapshot.DayGroup(day: day, items: items, spent: items.total(\.transaction.spending))
            }
            .sorted { $0.day > $1.day }
        let months = Dictionary(grouping: days, by: \.day.monthKey)
            .map { ActivitySnapshot.MonthGroup(month: $0.key, days: $0.value) }
            .sorted { $0.month > $1.month }
        return .loaded(ActivitySnapshot(
            money: money,
            months: months,
            matchCount: items.count
        ))
    }

    /// Returns what was removed so it can be offered back.
    func delete(_ item: TransactionItem) async -> Transaction? {
        actionFailed = false
        do {
            try await repository.apply(.removeTransaction(item.id))
            return item.transaction
        } catch {
            actionFailed = true
            return nil
        }
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func refresh() {
        if let latest { state = state(for: latest) }
    }

    private func matches(_ item: TransactionItem, money: MoneyFormat) -> Bool {
        switch filter {
        case .all: break
        case .spending: guard item.transaction.kind == .expense else { return false }
        case .income: guard item.transaction.kind == .income else { return false }
        case .refunds: guard item.transaction.kind == .refund else { return false }
        }
        let needle = trimmedQuery
        guard !needle.isEmpty else { return true }
        return [item.title, item.subtitle ?? "", money.string(item.transaction.amount)]
            .contains { $0.localizedStandardContains(needle) }
    }
}
