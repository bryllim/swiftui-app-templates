import Foundation
@testable import Pearl

/// A plain month for sums: 3,100.00 in, 31 days, nothing else unless a test adds it.
enum Fixture {
    static let today = Day(2026, 5, 11)
    static let clock = AppClock.fixed(today)
    static let month = MonthKey(year: 2026, month: 5)

    static func ledger(income: Int = 310_000, setAside: Int = 0, limits: [UUID: Money] = [:]) -> Ledger {
        var ledger = Ledger.blank()
        ledger.plans = [MonthPlan(month: month, income: Money(income), setAside: Money(setAside), limits: limits)]
        return ledger
    }

    static func entry(
        _ kind: Transaction.Kind = .expense, _ amount: Int, on day: Day = today,
        category: UUID? = Category.groceries.id, note: String = "", bill: UUID? = nil
    ) -> Transaction {
        Transaction(
            kind: kind, amount: Money(amount), categoryID: kind == .income ? nil : category,
            note: note, day: day, createdAt: day.noonUTC, billID: bill
        )
    }
}

extension Ledger {
    func outlook(_ today: Day = Fixture.today) -> MonthOutlook {
        MonthOutlook(ledger: self, month: today.monthKey, today: today)
    }
}
