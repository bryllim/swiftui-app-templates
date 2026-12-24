import Foundation

/// A month day by day: everyday money left at the end of each day, against an even plan.
struct MonthSeries: Hashable, Sendable {
    struct Point: Identifiable, Hashable, Sendable {
        let day: Day
        /// Everyday money left at the end of this day. Negative once the month is overspent.
        let level: Money
        /// Where the level would be if the money went out evenly.
        let planned: Money
        /// Net everyday spending on this day. Negative when refunds win.
        let spent: Money

        var id: Day { day }
        var ahead: Money { level - planned }
    }

    let month: MonthKey
    let pool: Money
    /// Days that have happened, in order. The whole month once it is over.
    let points: [Point]
    /// An even day's spending.
    let plannedShare: Money

    init(ledger: Ledger, month: MonthKey, today: Day) {
        let outlook = MonthOutlook(ledger: ledger, month: month, today: today)
        self.month = month
        pool = outlook.everydayPool
        plannedShare = outlook.plannedShare

        let byDay = Dictionary(grouping: ledger.transactions(in: month).filter(\.isEveryday), by: \.day)
        var level = pool
        var points: [Point] = []
        for day in month.days where day <= today {
            let spent = (byDay[day] ?? []).total(\.spending)
            level = level - spent
            points.append(Point(day: day, level: level, planned: Self.planned(pool, after: day, of: month), spent: spent))
        }
        self.points = points
    }

    func point(on day: Day) -> Point? { points.first { $0.day == day } }

    /// Lowest and highest levels the chart must fit, always including zero.
    var bounds: (low: Money, high: Money) {
        let levels = points.map(\.level) + [pool, .zero]
        return (levels.min() ?? .zero, levels.max() ?? .zero)
    }

    private static func planned(_ pool: Money, after day: Day, of month: MonthKey) -> Money {
        guard pool.minor > 0 else { return .zero }
        return Money(pool.minor * (month.dayCount - day.day) / month.dayCount)
    }
}
