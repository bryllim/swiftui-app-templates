import Foundation

/// The time and the place, injected so tests can stand at midnight or cross a date line.
struct JournalClock: Sendable {
    var now: @Sendable () -> Date
    var timeZone: @Sendable () -> TimeZone

    var today: LocalDay { LocalDay(now(), in: timeZone()) }

    /// `autoupdatingCurrent` because `current` can hold on to the zone the app launched in.
    static let live = JournalClock(now: { Date() }, timeZone: { .autoupdatingCurrent })

    static func fixed(_ date: Date, _ timeZone: TimeZone = .gmt) -> JournalClock {
        JournalClock(now: { date }, timeZone: { timeZone })
    }
}
