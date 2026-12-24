import Foundation
import Testing
@testable import Klang

struct RestTimerTests {
    private let start = Fixtures.noon

    @Test func readsFromDatesNotTicks() {
        let rest = RestTimer(startedAt: start, duration: 180)
        #expect(rest.secondsShown(at: start) == 180)
        #expect(rest.secondsShown(at: start.addingTimeInterval(0.4)) == 180)
        #expect(rest.secondsShown(at: start.addingTimeInterval(73)) == 107)
        #expect(rest.fractionLeft(at: start.addingTimeInterval(90)) == 0.5)
        #expect(!rest.isOver(at: start.addingTimeInterval(179.9)))
        #expect(rest.isOver(at: start.addingTimeInterval(180)))
        #expect(rest.secondsShown(at: start.addingTimeInterval(9000)) == 0)
    }

    @Test func aClockSetBackNeverShowsMoreThanTheWholeRest() {
        #expect(RestTimer(startedAt: start, duration: 90).remaining(at: start.addingTimeInterval(-3600)) == 90)
    }

    @Test func survivesASaveAndRestore() throws {
        let rest = RestTimer(startedAt: start, duration: 90)
        let restored = try JSONDecoder().decode(RestTimer.self, from: JSONEncoder().encode(rest))
        #expect(restored.secondsShown(at: start.addingTimeInterval(60)) == 30)
    }

    @Test func extendingMovesTheEndAndStaysInRange() {
        var rest = RestTimer(startedAt: start, duration: 60)
        let later = start.addingTimeInterval(50)
        rest.extend(by: 15, now: later)
        #expect(rest.secondsShown(at: later) == 25)
        rest.extend(by: -60, now: later)
        #expect(rest.isOver(at: later))
        rest.extend(by: 9000, now: later)
        #expect(rest.secondsShown(at: later) == 595)
    }

    @Test func clocksAndWords() {
        #expect(DurationFormat.clock(65) == "1:05" && DurationFormat.clock(0) == "0:00")
        #expect(DurationFormat.words(52 * 60) == "52 min" && DurationFormat.words(64 * 60) == "1 h 4 min")
        #expect(DurationFormat.words(3600) == "1 h" && DurationFormat.words(10) == "under a minute")
        #expect(DurationFormat.spoken(61) == "1 minute 1 second" && DurationFormat.spoken(0) == "0 seconds")
    }
}

struct SessionTimeTests {
    @Test func durationIgnoresTheClocksChanging() {
        // 1:30 to 3:30 by the wall on the morning New York springs forward is one hour.
        var session = Fixtures.session(Fixtures.date(2026, 3, 8, 1, 30), [])
        session.endedAt = Fixtures.date(2026, 3, 8, 3, 30)
        #expect(session.duration == 3600)
    }

    @Test func aForgottenSessionEndsSoonAfterItsLastSet() {
        let last = Fixtures.noon
        let session = Fixtures.session(last.addingTimeInterval(-3000), [Fixtures.set(100, 5, at: last)])
        #expect(session.endDate(finishingAt: last.addingTimeInterval(600)) == last.addingTimeInterval(600))
        #expect(session.endDate(finishingAt: last.addingTimeInterval(14 * 3600)) == last.addingTimeInterval(300))
    }
}

struct CalendarTests {
    private let calendar = Fixtures.calendar

    private func months(_ dates: [Date]) -> [TrainingMonth] {
        TrainingMonth.group(dates.map { Fixtures.session($0, [Fixtures.set(100, 5, at: $0)]) }, calendar: calendar)
    }

    @Test func lateOnTheThirtyFirstBelongsToTheThirtyFirst() {
        let result = months([Fixtures.date(2026, 10, 31, 23, 50), Fixtures.date(2026, 11, 1, 0, 10)])
        #expect(result.map { calendar.component(.month, from: $0.start) } == [11, 10])
        #expect(result.map(\.entries.count) == [1, 1] && result[0].volumeInKilograms == 500)
    }

    @Test func newestComesFirstWhateverTheOrderItWasFiledIn() {
        let days = [Fixtures.date(2026, 5, 4), Fixtures.date(2026, 5, 20), Fixtures.date(2026, 5, 11)]
        #expect(months(days)[0].entries.map(\.session.startedAt) == [days[1], days[2], days[0]])
    }

    @Test func daysOffAreWholeDaysAndCrossMonths() {
        // Late one evening, early the next morning, then a gap that runs over the end of October and a clock change.
        let result = months([Fixtures.date(2026, 10, 29, 23), Fixtures.date(2026, 10, 30, 6), Fixtures.date(2026, 11, 2, 6), Fixtures.date(2026, 11, 2, 18)])
        #expect(result.flatMap(\.entries).map(\.daysOff) == [0, 2, 0, 0])
    }

    @Test func relativeDaysCountCalendarDays() {
        let now = Fixtures.date(2026, 11, 2, 0, 5)
        func say(_ date: Date) -> String { DayFormat.relative(date, now: now, calendar: calendar) }
        #expect(say(Fixtures.date(2026, 11, 2, 0, 1)) == "Today")
        // 24 hours and 6 minutes earlier, because 1 November has 25 hours. Still yesterday.
        #expect(say(Fixtures.date(2026, 11, 1, 0, 1)) == "Yesterday")
        #expect(say(Fixtures.date(2026, 10, 30, 23, 0)) == "3 days ago")
        #expect(say(Fixtures.date(2026, 10, 20)) == "October 20")
    }

    @Test func rangesUseTheCalendar() {
        let now = Fixtures.date(2026, 3, 20, 9)
        #expect(ProgressRange.eightWeeks.start(from: now, calendar: calendar) == Fixtures.date(2026, 1, 23, 9))
        #expect(ProgressRange.all.start(from: now, calendar: calendar) == nil)
    }
}
