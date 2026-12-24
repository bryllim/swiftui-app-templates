import Foundation

/// A calendar date with no time and no time zone.
///
/// Trips are counted in days, and which day it is depends on where you stand. So a `Day` is only ever made
/// from an instant together with a time zone, and arithmetic is on a whole-day count.
struct Day: Hashable, Comparable, Sendable, Identifiable {
    /// Days since 1 January 1970 in the Gregorian calendar.
    let number: Int

    var id: Int { number }

    init(number: Int) { self.number = number }

    init(_ date: Date, in zone: TimeZone) {
        number = Int(((date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date))) / 86_400).rounded(.down))
    }

    /// Howard Hinnant's `days_from_civil`: exact for every Gregorian date.
    init(_ year: Int, _ month: Int, _ day: Int) {
        let shifted = month <= 2 ? year - 1 : year, era = Self.floorDivide(shifted, 400), yearOfEra = shifted - era * 400
        let dayOfYear = (153 * ((month + 9) % 12) + 2) / 5 + day - 1
        number = era * 146_097 + yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear - 719_468
    }

    static func < (lhs: Day, rhs: Day) -> Bool { lhs.number < rhs.number }
    static func + (lhs: Day, rhs: Int) -> Day { Day(number: lhs.number + rhs) }
    static func - (lhs: Day, rhs: Int) -> Day { Day(number: lhs.number - rhs) }
    static func - (lhs: Day, rhs: Day) -> Int { lhs.number - rhs.number }

    var civil: (year: Int, month: Int, day: Int) {
        let shifted = number + 719_468, era = Self.floorDivide(shifted, 146_097), dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100), fromMarch = (5 * dayOfYear + 2) / 153
        let month = fromMarch < 10 ? fromMarch + 3 : fromMarch - 9
        return (yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, dayOfYear - (153 * fromMarch + 2) / 5 + 1)
    }

    /// Noon at Greenwich, for formatting with a formatter that is set to Greenwich.
    var noon: Date { Date(timeIntervalSince1970: Double(number) * 86_400 + 43_200) }

    /// A time on this day by the clock of a place. A time the clocks skip in spring becomes the one after it.
    func at(_ hour: Int, _ minute: Int = 0, in zone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let (year, month, day) = civil
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
            ?? Date(timeIntervalSince1970: Double(number) * 86_400 + Double(hour * 3_600 + minute * 60 - zone.secondsFromGMT()))
    }

    private static func floorDivide(_ value: Int, _ divisor: Int) -> Int {
        value >= 0 ? value / divisor : (value - divisor + 1) / divisor
    }
}

extension Day: Codable {
    /// `2026-03-14`, so the file stays readable by a person.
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
        let container = try decoder.singleValueContainer(), text = try container.decode(String.self)
        guard let day = Day(isoString: text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a date: \(text)")
        }
        self = day
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(isoString)
    }
}
