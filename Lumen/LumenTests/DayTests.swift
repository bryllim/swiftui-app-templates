import Foundation
import Testing
@testable import Lumen

struct DayTests {
    @Test func countsFromTheEpoch() {
        #expect(Day(1970, 1, 1).number == 0)
        #expect(Day(2000, 3, 1).number == 11_017)
        #expect(Day(1969, 12, 31).number == -1)
    }

    /// Eighty years of dates against Foundation, including the leap day in 2000 and none in 2100.
    @Test func agreesWithFoundation() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        for number in stride(from: Day(2024, 1, 1).number, to: Day(2104, 1, 1).number, by: 1) {
            let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: Date(timeIntervalSince1970: Double(number) * 86_400))
            let day = Day(number: number)
            try #require(day.civil == (parts.year!, parts.month!, parts.day!))
            try #require(day.weekday.rawValue == (parts.weekday! + 5) % 7 + 1)
            try #require(Day(day.year, day.month, day.dayOfMonth) == day)
        }
    }

    @Test func crossesMonthAndYearEnds() {
        #expect(Day(2026, 1, 31) + 1 == Day(2026, 2, 1))
        #expect(Day(2028, 2, 28) + 1 == Day(2028, 2, 29))
    }

    @Test(arguments: [(Weekday.monday, Day(2026, 3, 9)), (.sunday, Day(2026, 3, 8)), (.saturday, Day(2026, 3, 7))])
    func findsTheStartOfTheWeek(first: Weekday, expected: Day) {
        #expect(Day(2026, 3, 12).startOfWeek(first) == expected)
        #expect(expected.startOfWeek(first) == expected)
    }

    @Test func readsAndRejectsText() {
        #expect(Day(isoString: "2026-03-09") == Day(2026, 3, 9))
        #expect(Day(isoString: "2026-02-31") == nil)
        #expect(Day(isoString: "yesterday") == nil)
    }
}

struct DayClockTests {
    private let newYork = TimeZone(identifier: "America/New_York")!
    private let manila = TimeZone(identifier: "Asia/Manila")!

    private func instant(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    @Test func smallHoursBelongToTheEveningBefore() {
        let clock = DayClock(rolloverHour: 3, timeZone: manila)
        #expect(clock.day(at: FixedTime(Day(2026, 3, 13), hour: 1, minute: 20, timeZone: manila).now) == Day(2026, 3, 12))
        #expect(clock.day(at: FixedTime(Day(2026, 3, 13), hour: 2, minute: 59, timeZone: manila).now) == Day(2026, 3, 12))
        #expect(clock.day(at: FixedTime(Day(2026, 3, 13), hour: 3, timeZone: manila).now) == Day(2026, 3, 13))
    }

    @Test func midnightRolloverFollowsTheDate() {
        let clock = DayClock(rolloverHour: 0, timeZone: manila)
        #expect(clock.day(at: FixedTime(Day(2026, 3, 13), hour: 0, minute: 1, timeZone: manila).now) == Day(2026, 3, 13))
    }

    @Test func rolloverAcrossMonthEnd() {
        let clock = DayClock(rolloverHour: 3, timeZone: manila)
        #expect(clock.day(at: FixedTime(Day(2026, 3, 1), hour: 2, timeZone: manila).now) == Day(2026, 2, 28))
    }

    /// 8 March 2026: New York jumps from 1:59 to 3:00.
    @Test func springForward() {
        let clock = DayClock(rolloverHour: 3, timeZone: newYork)
        #expect(clock.day(at: instant("2026-03-08T06:59:59Z")) == Day(2026, 3, 7))
        #expect(clock.day(at: instant("2026-03-08T07:00:00Z")) == Day(2026, 3, 8))
        // A rollover hour that does not exist that day happens as the gap closes.
        let two = DayClock(rolloverHour: 2, timeZone: newYork)
        #expect(two.day(at: instant("2026-03-08T06:59:59Z")) == Day(2026, 3, 7))
        #expect(two.day(at: instant("2026-03-08T07:00:00Z")) == Day(2026, 3, 8))
        #expect(two.nextRollover(after: instant("2026-03-08T05:00:00Z")) == instant("2026-03-08T07:00:00Z"))
    }

    /// 1 November 2026: 1:00 to 1:59 happens twice in New York.
    @Test func fallBack() {
        let clock = DayClock(rolloverHour: 3, timeZone: newYork)
        #expect(clock.day(at: instant("2026-11-01T05:30:00Z")) == Day(2026, 10, 31))
        #expect(clock.day(at: instant("2026-11-01T06:30:00Z")) == Day(2026, 10, 31))
        #expect(clock.day(at: instant("2026-11-01T07:30:00Z")) == Day(2026, 10, 31))
        #expect(clock.day(at: instant("2026-11-01T08:00:00Z")) == Day(2026, 11, 1))
    }

    /// For every rollover hour, through both clock changes, in zones with awkward
    /// rules: the day never goes backwards, never skips, and turns exactly when
    /// `nextRollover` says it will.
    @Test(arguments: ["America/New_York", "Europe/London", "Australia/Lord_Howe", "Africa/Cairo", "Asia/Manila", "America/Havana"], 0...6)
    func theDayTurnsOnceAndOnTime(zone: String, hour: Int) throws {
        let clock = DayClock(rolloverHour: hour, timeZone: try #require(TimeZone(identifier: zone)))
        var moment = instant("2026-01-01T12:00:00Z")
        var day = clock.day(at: moment)
        while moment < instant("2027-01-02T00:00:00Z") {
            let turn = clock.nextRollover(after: moment)
            try #require(clock.day(at: turn.addingTimeInterval(-1)) == day, "early at \(turn)")
            try #require(clock.day(at: turn) == day + 1, "late at \(turn)")
            (moment, day) = (turn, day + 1)
        }
    }

    @Test func travelChangesTheDateButNotTheRecord() {
        // One instant: already Friday in Manila, still Thursday in New York.
        let moment = instant("2026-03-13T01:00:00Z")
        #expect(DayClock(rolloverHour: 3, timeZone: manila).day(at: moment) == Day(2026, 3, 13))
        #expect(DayClock(rolloverHour: 3, timeZone: newYork).day(at: moment) == Day(2026, 3, 12))
    }

    @Test func rolloverHourIsKeptInRange() {
        #expect(DayClock(rolloverHour: 23, timeZone: manila).rolloverHour == 6)
        #expect(DayClock(rolloverHour: -2, timeZone: manila).rolloverHour == 0)
    }
}
