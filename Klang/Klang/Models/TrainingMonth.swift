import Foundation

/// A month of the log, newest session first.
struct TrainingMonth: Identifiable, Hashable, Sendable {
    struct Entry: Identifiable, Hashable, Sendable {
        let session: Session
        /// Whole days without training between this session and the one before it.
        let daysOff: Int
        var id: Session.ID { session.id }
    }

    /// First instant of the month in the calendar it was built with.
    let start: Date
    let entries: [Entry]

    var id: Date { start }
    var volumeInKilograms: Double { entries.reduce(0) { $0 + $1.session.volumeInKilograms } }

    /// Groups by the calendar the lifter lives in: a set at 23:50 on the 31st belongs to the 31st, and a
    /// 23-hour day is still one day.
    static func group(_ sessions: [Session], calendar: Calendar) -> [TrainingMonth] {
        let newestFirst = sessions.sorted { $0.startedAt > $1.startedAt }
        let entries = newestFirst.enumerated().map { index, session in
            guard index + 1 < newestFirst.count else { return Entry(session: session, daysOff: 0) }
            let from = calendar.startOfDay(for: newestFirst[index + 1].startedAt), to = calendar.startOfDay(for: session.startedAt)
            return Entry(session: session, daysOff: max((calendar.dateComponents([.day], from: from, to: to).day ?? 0) - 1, 0))
        }
        let byMonth = Dictionary(grouping: entries) { entry in
            calendar.dateInterval(of: .month, for: entry.session.startedAt)?.start ?? entry.session.startedAt
        }
        return byMonth.keys.sorted(by: >).map { TrainingMonth(start: $0, entries: byMonth[$0] ?? []) }
    }
}

enum DayFormat {
    /// "Today", "Yesterday", "3 days ago", then a date. Counts calendar days, not 24-hour blocks.
    static func relative(_ date: Date, now: Date, calendar: Calendar) -> String {
        let from = calendar.startOfDay(for: date), to = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: from, to: to).day ?? 0
        switch days {
        case 0: return "Today"
        case 1: return "Yesterday"
        case 2...6: return "\(days) days ago"
        default: return dayAndMonth(date, calendar: calendar)
        }
    }

    static func dayAndMonth(_ date: Date, calendar: Calendar) -> String {
        date.formatted(style(calendar).day().month(.wide))
    }

    static func full(_ date: Date, calendar: Calendar) -> String {
        date.formatted(style(calendar).weekday(.wide).day().month(.wide))
    }

    static func weekday(_ date: Date, calendar: Calendar) -> String {
        date.formatted(style(calendar).weekday(.wide))
    }

    static func month(_ date: Date, calendar: Calendar) -> String {
        date.formatted(style(calendar).month(.wide))
    }

    static func shortMonth(_ date: Date, calendar: Calendar) -> String {
        date.formatted(style(calendar).month(.abbreviated))
    }

    static func year(_ date: Date, calendar: Calendar) -> String {
        date.formatted(style(calendar).year())
    }

    private static func style(_ calendar: Calendar) -> Date.FormatStyle {
        Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
    }
}

extension String {
    /// "Yesterday" in the middle of a sentence.
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
