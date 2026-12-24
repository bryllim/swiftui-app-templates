import Foundation
import Testing
@testable import Pearl

@Suite("Days and months")
struct DayTests {
    @Test("The same instant is a different day in Manila and New York")
    func timeZones() throws {
        let instant = try #require(ISO8601DateFormatter().date(from: "2026-01-31T18:30:00Z"))
        #expect(Day(instant, in: try #require(TimeZone(identifier: "Asia/Manila"))) == Day(2026, 2, 1))
        #expect(Day(instant, in: try #require(TimeZone(identifier: "America/New_York"))) == Day(2026, 1, 31))
    }

    @Test("Clock changes do not add or lose a day")
    func daylightSaving() throws {
        // Clocks go forward in New York on 8 March 2026 and back on 1 November.
        #expect(Day(2026, 3, 7).adding(days: 1) == Day(2026, 3, 8))
        #expect(Day(2026, 3, 7).days(until: Day(2026, 3, 9)) == 2)
        #expect(Day(2026, 10, 31).days(until: Day(2026, 11, 2)) == 2)
        let zone = try #require(TimeZone(identifier: "America/New_York"))
        let lateOnTheShortDay = try #require(ISO8601DateFormatter().date(from: "2026-03-09T03:59:00Z"))
        #expect(Day(lateOnTheShortDay, in: zone) == Day(2026, 3, 8))
    }

    @Test("Adding days crosses months, years and leap days")
    func boundaries() {
        #expect(Day(2026, 12, 31).adding(days: 1) == Day(2027, 1, 1))
        #expect(Day(2028, 2, 28).adding(days: 1) == Day(2028, 2, 29))
        #expect(Day(2026, 3, 1).adding(days: -1) == Day(2026, 2, 28))
    }

    @Test("Month arithmetic wraps the year both ways")
    func months() {
        #expect(MonthKey(year: 2026, month: 12).adding(months: 1) == MonthKey(year: 2027, month: 1))
        #expect(MonthKey(year: 2026, month: 1).adding(months: -1) == MonthKey(year: 2025, month: 12))
        #expect(MonthKey(year: 2026, month: 5).adding(months: -29) == MonthKey(year: 2023, month: 12))
        #expect(MonthKey(year: 2028, month: 2).dayCount == 29)
    }

    @Test("A bill due on the 31st falls on the last day of short months")
    func clampedDueDay() {
        #expect(MonthKey(year: 2026, month: 2).day(clamping: 31) == Day(2026, 2, 28))
        #expect(MonthKey(year: 2026, month: 4).day(clamping: 31) == Day(2026, 4, 30))
        #expect(MonthKey(year: 2026, month: 5).day(clamping: 31) == Day(2026, 5, 31))
    }

    @Test("Days order by date")
    func ordering() {
        #expect(Day(2026, 2, 28) < Day(2026, 3, 1))
        #expect(Day(2025, 12, 31) < Day(2026, 1, 1))
        #expect(Day(2026, 5, 24).weekday == 1)
    }
}
