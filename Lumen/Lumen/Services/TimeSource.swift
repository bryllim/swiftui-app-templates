import Foundation

/// Where "now" and "here" come from. Injected so tests and previews can stand
/// at 1:20 am on any date, in any time zone.
protocol TimeSource: Sendable {
    var now: Date { get }
    var timeZone: TimeZone { get }
}

extension TimeSource {
    func dayClock(rolloverHour: Int) -> DayClock {
        DayClock(rolloverHour: rolloverHour, timeZone: timeZone)
    }
}

struct SystemTime: TimeSource {
    var now: Date { Date() }
    /// `TimeZone.current` is cached per process; the autoupdating zone follows the traveller.
    var timeZone: TimeZone { .autoupdatingCurrent }
}

struct FixedTime: TimeSource {
    var now: Date
    var timeZone: TimeZone

    init(now: Date, timeZone: TimeZone = .current) {
        self.now = now
        self.timeZone = timeZone
    }

    init(_ day: Day, hour: Int, minute: Int = 0, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = DateComponents(year: day.year, month: day.month, day: day.dayOfMonth, hour: hour, minute: minute)
        now = calendar.date(from: parts) ?? Date(timeIntervalSince1970: Double(day.number) * 86_400)
        self.timeZone = timeZone
    }
}
