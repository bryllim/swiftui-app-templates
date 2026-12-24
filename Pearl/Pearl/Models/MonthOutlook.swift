import Foundation

/// Where a month's money stands, and what that means for today.
///
///     income − savings − bills            = everyday money for the month
///     everyday money − spent before today = left, shared evenly over the days that remain
///     today's share − spent today         = what you can still spend today
struct MonthOutlook: Hashable, Sendable {
    let month: MonthKey
    let today: Day

    /// The plan's income, or what actually arrived once that is more. Logging a payday that was
    /// already in the plan therefore changes nothing, and extra money counts as soon as it lands.
    let income: Money
    /// The planned set-aside, or what went into goals if that is more, less anything taken back out.
    let savings: Money
    let billsPaid: Money
    let billsToCome: Money
    /// Everyday spending on every day but today, net of refunds.
    let spentBefore: Money
    let spentToday: Money
    /// Refunds dated today. They go back into the month rather than making today look huge.
    let refundedToday: Money

    init(ledger: Ledger, month: MonthKey, today: Day) {
        self.month = month
        self.today = today
        let plan = ledger.plan(for: month)
        let entries = ledger.transactions(in: month)

        income = max(plan.income, entries.filter { $0.kind == .income }.total(\.amount))

        let movements = ledger.goals.flatMap(\.movements).filter { $0.day.monthKey == month }
        let deposits = movements.filter { !$0.amount.isNegative }.total(\.amount)
        let withdrawals = movements.filter(\.amount.isNegative).total(\.amount)
        savings = max(plan.setAside, deposits) + withdrawals

        billsPaid = entries.filter { $0.billID != nil }.total(\.spending)
        // Only the running month still expects bills. An old one is what was actually paid.
        let expectsBills = month == today.monthKey
        billsToCome = expectsBills
            ? ledger.bills.filter { ledger.payment(of: $0, in: month) == nil }.total(\.amount)
            : .zero

        let everyday = entries.filter(\.isEveryday)
        spentBefore = everyday.filter { $0.day != today }.total(\.spending)
        spentToday = everyday.filter { $0.day == today && $0.kind == .expense }.total(\.amount)
        refundedToday = everyday.filter { $0.day == today && $0.kind == .refund }.total(\.amount)
    }

    /// What the month has for day-to-day spending once savings and bills are covered.
    var everydayPool: Money { income - savings - billsPaid - billsToCome }

    /// Days left in the month, counting today.
    var daysLeft: Int { max(today.days(until: month.last) + 1, 1) }

    /// What an even month would allow every day.
    var plannedShare: Money { everydayPool.share(over: month.dayCount) }

    /// Everyday money on hand before today's spending.
    private var openingBalance: Money { everydayPool - spentBefore + refundedToday }

    /// Today's fair share of what is left.
    var todayShare: Money { openingBalance.share(over: daysLeft) }

    /// The app's one number.
    var leftToday: Money { todayShare - spentToday }

    /// Everyday money left for the rest of the month.
    var leftThisMonth: Money { openingBalance - spentToday }

    /// What each remaining day gets if nothing more is spent today. Nil on the last day.
    var tomorrowShare: Money? {
        daysLeft > 1 ? leftThisMonth.share(over: daysLeft - 1) : nil
    }

    var pace: MonthPace {
        if leftThisMonth.isNegative { return .over }
        if leftToday.isNegative || leftThisMonth == .zero { return .low }
        let ratio = todayShare.fraction(of: plannedShare)
        if ratio >= 0.95 { return .ahead }
        return ratio >= 0.7 ? .behind : .low
    }
}

/// How the month is going. The pearl's light and the copy both follow this.
enum MonthPace: String, CaseIterable, Sendable {
    /// On or ahead of an even pace.
    case ahead
    /// A bit behind it.
    case behind
    /// Each remaining day has to be small, or today went past its share.
    case low
    /// The month's money is gone.
    case over
}
