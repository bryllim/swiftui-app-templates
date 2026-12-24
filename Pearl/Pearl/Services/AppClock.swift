import Foundation

/// The current time, injected so tests and screenshots can stand still.
struct AppClock: Sendable {
    var now: @Sendable () -> Date
    var timeZone: @Sendable () -> TimeZone

    var today: Day { Day(now(), in: timeZone()) }

    static let live = AppClock(now: { Date() }, timeZone: { .autoupdatingCurrent })

    static func fixed(_ day: Day, hour: Int = 12) -> AppClock {
        let instant = day.noonUTC.addingTimeInterval(TimeInterval((hour - 12) * 3600))
        return AppClock(now: { instant }, timeZone: { .gmt })
    }
}
