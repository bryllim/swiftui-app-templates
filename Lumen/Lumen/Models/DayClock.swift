import Foundation

/// Decides which `Day` an instant belongs to.
///
/// A day here does not end at midnight. Until the rollover hour, the small hours
/// still belong to the evening before, so a habit done at 1 am on Friday counts for Thursday.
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

    /// True in the small hours that still belong to the previous evening.
    func isAfterMidnight(at instant: Date) -> Bool {
        calendar.component(.hour, from: instant) < rolloverHour
    }

    /// The moment the current day ends. If the clocks skip the rollover hour,
    /// this is the first moment after the gap.
    func nextRollover(after instant: Date) -> Date {
        let match = DateComponents(hour: rolloverHour, minute: 0, second: 0)
        let expected = calendar.nextDate(after: instant, matching: match, matchingPolicy: .nextTime,
                                         repeatedTimePolicy: .first, direction: .forward)
            ?? instant.addingTimeInterval(86_400)
        // Foundation looks past a gap for the next whole hour. Where clocks move by half
        // an hour (Lord Howe Island), the day has already ended when the gap closes.
        if let change = timeZone.nextDaylightSavingTimeTransition(after: instant),
           change < expected, day(at: change) > day(at: instant) {
            return change
        }
        return expected
    }
}
