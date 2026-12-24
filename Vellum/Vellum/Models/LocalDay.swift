import Foundation

/// A calendar day with no time zone attached.
///
/// An entry written on the 3rd in Lisbon is an entry for the 3rd, even when it is read in Manila
/// where that instant was already the 4th. So the day is captured once, when the entry is written,
/// and never derived from the timestamp again.
struct LocalDay: Hashable, Comparable, Sendable, Identifiable {
    let year: Int
    let month: Int
    let day: Int

    var id: Int { ordinal }

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init(_ date: Date, in timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    static func < (lhs: LocalDay, rhs: LocalDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    /// Days since 1 January 1970, by integer arithmetic (Howard Hinnant's `days_from_civil`).
    /// Going through `Date` would drag daylight saving into sums that have nothing to do with it.
    var ordinal: Int {
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = (shiftedYear >= 0 ? shiftedYear : shiftedYear - 399) / 400
        let yearOfEra = shiftedYear - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    init(ordinal: Int) {
        let shifted = ordinal + 719_468
        let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shiftedMonth = (5 * dayOfYear + 2) / 153
        let month = shiftedMonth + (shiftedMonth < 10 ? 3 : -9)
        self.init(
            year: yearOfEra + era * 400 + (month <= 2 ? 1 : 0),
            month: month,
            day: dayOfYear - (153 * shiftedMonth + 2) / 5 + 1
        )
    }

    func adding(days: Int) -> LocalDay { LocalDay(ordinal: ordinal + days) }

    var yearMonth: YearMonth { YearMonth(year: year, month: month) }

    /// 1 is Sunday, matching `Calendar.firstWeekday`.
    var weekday: Int { ((ordinal + 4) % 7 + 7) % 7 + 1 }
}

/// Stored as `2026-12-24` so the journal file can be read, and repaired, by a person.
extension LocalDay: Codable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let parts = try container.decode(String.self).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected a day as YYYY-MM-DD")
        }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(String(format: "%04d-%02d-%02d", year, month, day))
    }
}

struct YearMonth: Hashable, Comparable, Codable, Sendable, Identifiable {
    let year: Int
    let month: Int

    var id: Int { year * 12 + month }

    static func < (lhs: YearMonth, rhs: YearMonth) -> Bool { lhs.id < rhs.id }

    func adding(months: Int) -> YearMonth {
        let index = year * 12 + (month - 1) + months
        return YearMonth(year: Int((Double(index) / 12).rounded(.down)), month: ((index % 12) + 12) % 12 + 1)
    }

    var firstDay: LocalDay { LocalDay(year: year, month: month, day: 1) }

    var length: Int { adding(months: 1).firstDay.ordinal - firstDay.ordinal }

    var days: [LocalDay] { (1...length).map { LocalDay(year: year, month: month, day: $0) } }

    /// Empty cells before the 1st, for a week that starts on `firstWeekday`.
    func leadingBlanks(firstWeekday: Int) -> Int { (firstDay.weekday - firstWeekday + 7) % 7 }
}
