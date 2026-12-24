import Foundation

/// Reads days out of a list of sessions. Every rule about what counts lives here.
struct Ledger: Sendable {
    let sessions: [Session]
    let calendar: Calendar
    /// Asking the calendar is slow and is done once for each session, however often a day is asked for.
    private let days: [Day: [Session]]

    init(sessions: [Session], timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.sessions = sessions
        self.calendar = calendar
        days = Dictionary(grouping: sessions) { Self.day(of: $0.startedAt, in: calendar) }
            .mapValues { $0.sorted { $0.startedAt < $1.startedAt } }
    }

    /// A session belongs to the day it began on, even if it ran past midnight.
    func day(of instant: Date) -> Day { Self.day(of: instant, in: calendar) }

    private static func day(of instant: Date, in calendar: Calendar) -> Day {
        let parts = calendar.dateComponents([.year, .month, .day], from: instant)
        return Day(parts.year ?? 1970, parts.month ?? 1, parts.day ?? 1)
    }

    var daysWithSessions: [Day] { Array(days.keys) }

    /// Oldest first.
    func sessions(on day: Day) -> [Session] {
        days[day] ?? []
    }

    func minutes(on day: Day, project: Project.ID? = nil) -> Int {
        sessions(on: day).filter { project == nil || $0.projectID == project }.reduce(0) { $0 + $1.minutes }
    }

    /// Days in a row with at least one full session. Today only adds to it: a morning with nothing
    /// done yet has not broken anything.
    func streak(today: Day) -> Int {
        func isKept(_ day: Day) -> Bool { sessions(on: day).contains(where: \.isFull) }
        var length = isKept(today) ? 1 : 0
        var day = today - 1
        while isKept(day) {
            length += 1
            day = day - 1
        }
        return length
    }

    /// Whether the break that is due now is a long one.
    func isLongRestDue(today: Day, every: Int) -> Bool {
        let full = sessions(on: today).count(where: \.isFull)
        return every > 0 && full > 0 && full % every == 0
    }
}
