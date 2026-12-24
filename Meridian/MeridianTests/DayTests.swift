import Foundation
import Testing
@testable import Meridian

struct DayTests {
    @Test func daysCountLikeTheCalendar() {
        #expect(Day(1970, 1, 1).number == 0)
        #expect(Day(2027, 3, 1) - Day(2027, 2, 28) == 1)
        #expect(Day(2028, 3, 1) - Day(2028, 2, 28) == 2)
        #expect(Day(2100, 3, 1) - Day(2100, 2, 28) == 1, "2100 is not a leap year")
        for number in stride(from: -40_000, through: 60_000, by: 97) {
            let (year, month, day) = Day(number: number).civil
            #expect(Day(year, month, day).number == number)
        }
    }

    @Test func whichDayItIsDependsOnWhere() {
        let instant = Date(timeIntervalSince1970: 1_798_741_800) // 31 December 2026, 18:30 at Greenwich
        #expect(Day(instant, in: .gmt) == Day(2026, 12, 31))
        #expect(Day(instant, in: Stage.tokyo) == Day(2027, 1, 1))
    }

    @Test func daysAreKeptAsDates() throws {
        #expect(Day(2027, 1, 6).isoString == "2027-01-06")
        #expect(Day(isoString: "2027-01-06") == Day(2027, 1, 6))
        #expect(Day(isoString: "2026-02-31") == nil && Day(isoString: "soon") == nil)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([Day].self, from: Data(#"["2026-13-01"]"#.utf8)) }
    }

    // MARK: Daylight saving

    /// London's clocks go forward at 1 am on 28 March 2027.
    @Test func anHourThatDoesNotExistBecomesTheNext() {
        let day = Day(2027, 3, 28), skipped = day.at(1, 30, in: Stage.london)
        #expect(Moment(date: skipped, zoneID: "Europe/London").minuteOfDay == 2 * 60 + 30)
        #expect((day + 1).at(0, in: Stage.london).timeIntervalSince(day.at(0, in: Stage.london)) == 23 * 3_600)
        #expect((Day(2027, 10, 31) + 1).at(0, in: Stage.london).timeIntervalSince(Day(2027, 10, 31).at(0, in: Stage.london)) == 25 * 3_600)
    }

    @Test func movingATripAcrossAClockChangeKeepsTheTimeOnTheClock() {
        let before = Moment(date: Day(2027, 3, 26).at(9, 35, in: Stage.london), zoneID: "Europe/London")
        let after = before.moved(byDays: 7)
        #expect(after.minuteOfDay == 9 * 60 + 35 && after.day == Day(2027, 4, 2))
        #expect(after.date.timeIntervalSince(before.date) == 7 * 86_400 - 3_600)
    }

    /// Both places change their clocks, on different days, so the difference depends on the date.
    @Test func theChangeOfClockIsTheOneOnTheDay() {
        func change(_ day: Day) -> Int {
            let start = Moment(date: day.at(10, in: Stage.london), zoneID: "Europe/London")
            return Stage.item(.flight, from: start, to: Moment(date: start.date.addingTimeInterval(8 * 3_600), zoneID: "America/New_York")).clockChange / 3_600
        }
        #expect(change(Day(2027, 1, 6)) == -5)
        #expect(change(Day(2027, 3, 20)) == -4)
        #expect(change(Day(2027, 6, 1)) == -5)
    }

    // MARK: The date line

    /// Sydney to Los Angeles lands before it takes off, by the clock.
    @Test func eastOverTheDateLineArrivesEarlierTheSameDay() {
        let start = Stage.moment(10, 0, "SYD"), end = Moment(date: start.date.addingTimeInterval(13.5 * 3_600), zoneID: "America/Los_Angeles")
        let flight = Stage.item(.flight, from: start, to: end, "SYD", "LAX")
        #expect(end.day == start.day && end.minuteOfDay < start.minuteOfDay)
        #expect(flight.clockChange == -19 * 3_600 && flight.duration == 13.5 * 3_600)
    }

    @Test func westOverTheDateLineLosesADay() {
        let start = Stage.moment(22, 0, "LAX"), end = Moment(date: start.date.addingTimeInterval(15 * 3_600), zoneID: "Australia/Sydney")
        #expect(end.day - start.day == 2)
        let trip = Stage.trip([Stage.item(.flight, from: start, to: end, "LAX", "SYD"),
                               Stage.item(from: Moment(date: end.date.addingTimeInterval(7_200), zoneID: end.zoneID), to: Moment(date: end.date.addingTimeInterval(10_800), zoneID: end.zoneID), "sydney")])
        let days = PlanLayout(trip).entries.compactMap { if case .day(let day, _) = $0.kind { day } else { nil } }
        #expect(days == [start.day, end.day], "the lost day has no heading")
    }

    @Test func theSameTimeOnAnotherClockIsAnotherInstant() {
        let london = Stage.moment(15), tokyo = london.in("Asia/Tokyo")
        #expect(tokyo.minuteOfDay == london.minuteOfDay && tokyo.day == london.day)
        #expect(london.date.timeIntervalSince(tokyo.date) == 9 * 3_600)
    }

    @Test func theClockBeingKeptFollowsTheJourneys() throws {
        let trip = Stage.japan, flight = try #require(trip.item(SampleTrips.flightID))
        #expect(trip.zone(at: flight.start.date - 1) == Stage.london)
        #expect(trip.zone(at: flight.start.date + 3_600) == Stage.london, "on the way it is still the clock left behind")
        #expect(trip.zone(at: flight.end.date) == Stage.tokyo)
        #expect(trip.city(at: flight.end.date) == "Tokyo" && trip.city(at: flight.start.date - 86_400) == "London")
        #expect(trip.start?.day == Day(2027, 1, 6) && trip.end?.day == Day(2027, 1, 13) && trip.length == 8)
    }
}
