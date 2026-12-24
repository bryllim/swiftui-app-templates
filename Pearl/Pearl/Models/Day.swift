import Foundation

/// A calendar day with no time and no time zone.
///
/// Spending belongs to the day it says on the receipt. Storing an instant instead would move
/// a late dinner into tomorrow, or into next month, when someone flies east or clocks change.
struct Day: Hashable, Comparable, Codable, Sendable, Identifiable {
    let year: Int
    let month: Int
    let day: Int

    var id: Self { self }
    var monthKey: MonthKey { MonthKey(year: year, month: month) }

    static func < (lhs: Day, rhs: Day) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    init(_ year: Int, _ month: Int, _ day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day an instant falls on for someone in `timeZone`.
    init(_ date: Date, in timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(parts.year ?? 1970, parts.month ?? 1, parts.day ?? 1)
    }

    /// Noon UTC on this day. Only for formatting and arithmetic in the UTC calendar below.
    var noonUTC: Date {
        Self.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    func adding(days: Int) -> Day {
        let date = Self.calendar.date(byAdding: .day, value: days, to: noonUTC) ?? noonUTC
        return Day(date, in: .gmt)
    }

    func days(until other: Day) -> Int {
        Self.calendar.dateComponents([.day], from: noonUTC, to: other.noonUTC).day ?? 0
    }

    /// 1 is Sunday, matching `Calendar.firstWeekday`.
    var weekday: Int { Self.calendar.component(.weekday, from: noonUTC) }

    func formatted(_ style: Date.FormatStyle) -> String {
        var style = style
        style.timeZone = .gmt
        return noonUTC.formatted(style)
    }

    /// "Today", "Yesterday", or a short date.
    func relativeName(to today: Day) -> String {
        switch days(until: today) {
        case 0: "Today"
        case 1: "Yesterday"
        case -1: "Tomorrow"
        default: formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
    }

    fileprivate static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}

/// One month of one year: the unit a plan covers.
struct MonthKey: Hashable, Comparable, Codable, Sendable, Identifiable {
    let year: Int
    let month: Int

    var id: Self { self }
    var first: Day { Day(year, month, 1) }
    var last: Day { Day(year, month, dayCount) }

    var dayCount: Int {
        Day.calendar.range(of: .day, in: .month, for: first.noonUTC)?.count ?? 30
    }

    static func < (lhs: MonthKey, rhs: MonthKey) -> Bool {
        (lhs.year, lhs.month) < (rhs.year, rhs.month)
    }

    func adding(months: Int) -> MonthKey {
        let index = year * 12 + (month - 1) + months
        let year = index >= 0 ? index / 12 : (index - 11) / 12
        return MonthKey(year: year, month: index - year * 12 + 1)
    }

    /// The given day of this month, pulled back to the last day in shorter months,
    /// so a bill due on the 31st is due on the 28th in February.
    func day(clamping day: Int) -> Day {
        Day(year, month, min(max(day, 1), dayCount))
    }

    var days: [Day] { (1...dayCount).map { Day(year, month, $0) } }

    var name: String { first.formatted(.dateTime.month(.wide)) }
}
