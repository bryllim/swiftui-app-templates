import Foundation

/// A calendar date with no time and no time zone.
///
/// Habits are done on a `Day`, never at an instant, so crossing a time zone or a
/// daylight-saving change cannot move something the user did to another date.
/// All arithmetic is on a whole-day count, which is why no `Calendar` appears here.
struct Day: Hashable, Comparable, Sendable, Identifiable {
    /// Days since 1 January 1970 in the proleptic Gregorian calendar.
    let number: Int

    var id: Int { number }

    init(number: Int) {
        self.number = number
    }

    /// Howard Hinnant's `days_from_civil`: exact for every Gregorian date.
    init(_ year: Int, _ month: Int, _ day: Int) {
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = Self.floorDivide(shiftedYear, 400)
        let yearOfEra = shiftedYear - era * 400
        let monthFromMarch = (month + 9) % 12
        let dayOfYear = (153 * monthFromMarch + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        number = era * 146_097 + dayOfEra - 719_468
    }

    static func < (lhs: Day, rhs: Day) -> Bool { lhs.number < rhs.number }
    static func + (lhs: Day, rhs: Int) -> Day { Day(number: lhs.number + rhs) }
    static func - (lhs: Day, rhs: Int) -> Day { Day(number: lhs.number - rhs) }
    static func - (lhs: Day, rhs: Day) -> Int { lhs.number - rhs.number }

    var year: Int { civil.year }
    var month: Int { civil.month }
    var dayOfMonth: Int { civil.day }

    var civil: (year: Int, month: Int, day: Int) {
        let shifted = number + 719_468
        let era = Self.floorDivide(shifted, 146_097)
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let monthFromMarch = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * monthFromMarch + 2) / 5 + 1
        let month = monthFromMarch < 10 ? monthFromMarch + 3 : monthFromMarch - 9
        return (yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, day)
    }

    /// 1 January 1970 was a Thursday.
    var weekday: Weekday {
        let index = ((number + 3) % 7 + 7) % 7
        return Weekday.allCases[index]
    }

    /// The first day of the week this date belongs to.
    func startOfWeek(_ firstWeekday: Weekday) -> Day {
        self - (weekday.rawValue - firstWeekday.rawValue + 7) % 7
    }

    var startOfMonth: Day { self - (dayOfMonth - 1) }

    private static func floorDivide(_ value: Int, _ divisor: Int) -> Int {
        value >= 0 ? value / divisor : (value - divisor + 1) / divisor
    }
}

// MARK: - Coding

extension Day: Codable, CodingKeyRepresentable {
    /// `2026-03-14`, so the journal file stays readable by a person.
    var isoString: String {
        let (year, month, day) = civil
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    init?(isoString: String) {
        let parts = isoString.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        let candidate = Day(parts[0], parts[1], parts[2])
        // Rejects dates such as 2026-02-31, which would otherwise roll into March.
        guard candidate.civil == (parts[0], parts[1], parts[2]) else { return nil }
        self = candidate
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let day = Day(isoString: text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a date: \(text)")
        }
        self = day
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(isoString)
    }

    private struct ISOKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ text: String) { stringValue = text }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    /// Lets `[Day: Date]` encode as a JSON object rather than a flat array.
    var codingKey: any CodingKey { ISOKey(isoString) }

    init?<T: CodingKey>(codingKey: T) {
        self.init(isoString: codingKey.stringValue)
    }
}
