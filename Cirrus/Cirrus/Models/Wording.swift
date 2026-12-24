import Foundation

/// Every phrase built from data, in one place. Times are said the way the reader's region says them.
struct Wording: Sendable, Equatable {
    var zone: TimeZone
    var locale: Locale = .autoupdatingCurrent

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        calendar.locale = locale
        return calendar
    }

    private func style() -> Date.FormatStyle { Date.FormatStyle(locale: locale, calendar: calendar, timeZone: zone) }

    /// "4 pm" or "16:00".
    func hour(_ date: Date) -> String {
        let nearest = Date(timeIntervalSince1970: (date.timeIntervalSince1970 / 1800).rounded() * 1800)
        let onTheHour = calendar.component(.minute, from: nearest) == 0
        let text = usesTwelveHours && onTheHour ? nearest.formatted(style().hour()) : nearest.formatted(style().hour().minute())
        return Self.tidy(text)
    }

    /// An hour as it is said at another moment: "4 pm", "10 am tomorrow" if it falls on the next day there, or "midnight",
    /// which belongs to the next day but which nobody calls tomorrow.
    ///
    /// - Parameter earlier: The last hour the same sentence named. Once it has said tomorrow it need not say so again.
    func hour(_ date: Date, from moment: Date, after earlier: Date? = nil) -> String {
        let nearest = Date(timeIntervalSince1970: (date.timeIntervalSince1970 / 1800).rounded() * 1800), day = calendar.startOfDay(for: nearest)
        if nearest == day { return calendar.dateComponents([.day], from: calendar.startOfDay(for: moment), to: day).day ?? 0 > 1 ? "midnight tomorrow" : "midnight" }
        let isKnown = earlier.map { calendar.startOfDay(for: $0) == day && $0 != day } ?? false
        return day == calendar.startOfDay(for: moment) || isKnown ? hour(nearest) : "\(hour(nearest)) tomorrow"
    }

    /// "4:20 pm" or "16:20".
    func clock(_ date: Date) -> String { Self.tidy(date.formatted(style().hour().minute())) }

    /// "Tuesday, 29 December" in the order the region uses.
    func day(_ date: Date) -> String { date.formatted(style().weekday(.wide).day().month(.wide)) }

    /// "29 December".
    func date(_ date: Date) -> String { date.formatted(style().day().month(.wide)) }

    func weekday(_ date: Date) -> String { date.formatted(style().weekday(.wide)) }
    func startOfDay(_ date: Date) -> Date { calendar.startOfDay(for: date) }

    func shortDay(_ date: Date) -> String { date.formatted(style().weekday(.abbreviated)) }

    /// "Today", "Tomorrow", "Yesterday" or the day of the week.
    func relativeDay(_ date: Date, now: Date) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        return switch days {
        case 0: "Today"
        case 1: "Tomorrow"
        case -1: "Yesterday"
        default: date.formatted(style().weekday(.wide))
        }
    }

    private var usesTwelveHours: Bool { [.oneToTwelve, .zeroToEleven].contains(locale.hourCycle) }

    /// Small letters for am and pm, and one kind of space, which never lets a time break across two lines.
    private static func tidy(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{202F}", with: "\u{A0}").replacingOccurrences(of: " ", with: "\u{A0}").replacingOccurrences(of: "AM", with: "am").replacingOccurrences(of: "PM", with: "pm")
    }

    /// "8 hours 14 minutes".
    static func length(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded()), h = minutes / 60, m = minutes % 60
        let hours = "\(h) hour\(h == 1 ? "" : "s")", rest = "\(m) minute\(m == 1 ? "" : "s")"
        return h == 0 ? rest : m == 0 ? hours : "\(hours) \(rest)"
    }

    /// "20 minutes old".
    static func age(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        switch minutes {
        case ..<2: return "a minute old"
        case ..<60: return "\(minutes) minutes old"
        case ..<120: return "an hour old"
        case ..<2880: return "\(minutes / 60) hours old"
        default: return "\(minutes / 1440) days old"
        }
    }
}
