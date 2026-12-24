import Foundation

/// One category's month: what it was given and what has gone.
struct CategoryStatus: Identifiable, Hashable, Sendable {
    let category: Category
    let limit: Money
    let spent: Money

    var id: UUID { category.id }
    var left: Money { limit - spent }
    var isOver: Bool { limit.minor > 0 && left.isNegative }
    /// Can go past 1 when over, and stays at 0 when refunds outweigh spending.
    var fill: Double { max(spent.fraction(of: limit), 0) }

    static func all(in ledger: Ledger, month: MonthKey) -> [CategoryStatus] {
        let limits = ledger.plan(for: month).limits
        let everyday = ledger.transactions(in: month).filter(\.isEveryday)
        // Spending whose category no longer exists still has to show up somewhere.
        let known = Set(ledger.categories.map(\.id))
        let spending = Dictionary(grouping: everyday) { entry -> UUID in
            guard let id = entry.categoryID, known.contains(id) else { return Category.otherID }
            return id
        }
        return ledger.categories.map { category in
            CategoryStatus(
                category: category,
                limit: limits[category.id] ?? .zero,
                spent: (spending[category.id] ?? []).total(\.spending)
            )
        }
    }
}

/// A bill in one particular month.
struct BillStatus: Identifiable, Hashable, Sendable {
    let bill: Bill
    let dueDay: Day
    let payment: Transaction?
    /// Days from today to the due date. Negative when it has passed.
    let daysAway: Int

    var id: UUID { bill.id }
    var isPaid: Bool { payment != nil }
    var amount: Money { payment?.amount ?? bill.amount }

    static func all(in ledger: Ledger, month: MonthKey, today: Day) -> [BillStatus] {
        ledger.bills.map { bill in
            let due = month.day(clamping: bill.dueDay)
            return BillStatus(
                bill: bill,
                dueDay: due,
                payment: ledger.payment(of: bill, in: month),
                daysAway: today.days(until: due)
            )
        }
        .sorted { ($0.dueDay, $0.bill.name) < ($1.dueDay, $1.bill.name) }
    }
}
