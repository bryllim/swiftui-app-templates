import Foundation

/// Where "now" and "here" come from, so tests and previews can stand at any moment.
protocol TimeSource: Sendable {
    var now: Date { get }
    var timeZone: TimeZone { get }
}

struct SystemTime: TimeSource {
    var now: Date { Date() }
    /// `TimeZone.current` is cached per process; the autoupdating zone follows the traveller.
    var timeZone: TimeZone { .autoupdatingCurrent }
}

/// Starts at a chosen moment and runs on from there.
struct ShiftedTime: TimeSource {
    private let shift: TimeInterval
    let timeZone: TimeZone

    init(startingAt moment: Date, timeZone: TimeZone = .current) {
        shift = moment.timeIntervalSince(Date())
        self.timeZone = timeZone
    }

    var now: Date { Date().addingTimeInterval(shift) }
}

extension Date {
    init(_ day: Day, hour: Int, minute: Int = 0, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = DateComponents(year: day.year, month: day.month, day: day.dayOfMonth, hour: hour, minute: minute)
        self = calendar.date(from: parts) ?? Date(timeIntervalSince1970: Double(day.number) * 86_400)
    }
}
