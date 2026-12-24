import Foundation

/// Decides which `Day` an instant belongs to.
///
/// A day here does not end at midnight. Until the rollover hour, the small hours
/// still belong to the evening before, so an answer given at 1 am on Friday counts for Thursday.
struct DayClock: Hashable, Sendable {
    var rolloverHour: Int
    var timeZone: TimeZone

    static let rolloverRange = 0...6

    init(rolloverHour: Int, timeZone: TimeZone) {
        self.rolloverHour = min(max(rolloverHour, Self.rolloverRange.lowerBound), Self.rolloverRange.upperBound)
        self.timeZone = timeZone
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// Reads the wall clock rather than subtracting hours from the instant: on
    /// the days clocks change, "three hours ago" and "before 3 am" are different things.
    func day(at instant: Date) -> Day {
        let parts = calendar.dateComponents([.year, .month, .day, .hour], from: instant)
        let date = Day(parts.year ?? 1970, parts.month ?? 1, parts.day ?? 1)
        return (parts.hour ?? 0) < rolloverHour ? date - 1 : date
    }
}
