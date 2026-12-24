import Foundation

/// Dates in words. `LocalDay` has no time zone, so it is always formatted in GMT to stay put.
enum DayText {
    private static func format(_ day: LocalDay, _ template: String) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let date = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)) ?? .now
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = .gmt
        formatter.locale = .current
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }

    static func weekday(_ day: LocalDay) -> String { format(day, "EEEE") }
    static func full(_ day: LocalDay) -> String { format(day, "EEEE d MMMM") }
    static func withYear(_ day: LocalDay) -> String { format(day, "d MMMM y") }
    static func month(_ month: YearMonth) -> String { format(month.firstDay, "MMMM") }
    static func monthAndYear(_ month: YearMonth) -> String { format(month.firstDay, "MMMM y") }

    /// "Today", "Yesterday", then the weekday and the date. The year only when it isn't this one.
    static func relative(_ day: LocalDay, to today: LocalDay) -> String {
        switch today.ordinal - day.ordinal {
        case 0: "Today"
        case 1: "Yesterday"
        default: day.year == today.year ? full(day) : withYear(day)
        }
    }

    /// Clock time where the entry was written.
    static func time(_ entry: Entry) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = entry.timeZone
        return entry.createdAt.formatted(style)
    }

    /// "Lisbon", but only when the entry was written somewhere the clocks disagree with here.
    static func elsewhere(_ entry: Entry, from here: TimeZone) -> String? {
        let there = entry.timeZone
        guard there.secondsFromGMT(for: entry.createdAt) != here.secondsFromGMT(for: entry.createdAt) else { return nil }
        return entry.timeZoneID.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") }
    }
}
