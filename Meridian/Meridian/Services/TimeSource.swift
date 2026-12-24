import Foundation

/// Where "now" and "here" come from, so that tests and previews can stand anywhere in a trip.
protocol TimeSource: Sendable {
    var now: Date { get }
    var zone: TimeZone { get }
}

extension TimeSource {
    /// The date on the phone. Screens ask `Desk.today(in:)`, which knows about the trip.
    var today: Day { Day(now, in: zone) }
}

struct SystemTime: TimeSource {
    var now: Date { Date() }
    /// `TimeZone.current` is read once per process. This one follows the traveller.
    var zone: TimeZone { .autoupdatingCurrent }
}

/// A clock that starts at some other moment and runs from there.
struct ShiftedTime: TimeSource {
    private let shift: TimeInterval
    var zone: TimeZone
    var now: Date { Date().addingTimeInterval(shift) }

    init(startingAt date: Date, zone: TimeZone = .current) {
        shift = date.timeIntervalSinceNow
        self.zone = zone
    }
}

/// A clock that stands still.
struct FixedTime: TimeSource {
    var now: Date
    var zone: TimeZone = .current
}
