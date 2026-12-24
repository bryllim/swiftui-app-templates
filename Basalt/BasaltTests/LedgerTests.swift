import Foundation
import Testing
@testable import Basalt

/// Days in a row, long breaks, hours and corrections.
struct LedgerTests {
    private func ledger(_ sessions: [Session]) -> Ledger { Ledger(sessions: sessions, timeZone: Stage.zone) }

    @Test func aStreakNeedsAFullSessionAndForgivesThisMorning() {
        let days = [1, 2, 3].map { Stage.session(daysAgo: $0) }
        #expect(ledger(days).streak(today: Stage.today) == 3)
        #expect(ledger(days + [Stage.session()]).streak(today: Stage.today) == 4)
        #expect(ledger([Stage.session(daysAgo: 2)]).streak(today: Stage.today) == 0)
        let cutShort = [Stage.session(daysAgo: 1), Stage.session(daysAgo: 2, minutes: 10), Stage.session(daysAgo: 3)]
        #expect(ledger(cutShort).streak(today: Stage.today) == 1)
    }

    @Test func longBreaksCountOnlyFullSessionsOfToday() {
        let full = (8..<12).map { Stage.session(hour: $0) }
        #expect(ledger(full).isLongRestDue(today: Stage.today, every: 4))
        #expect(!ledger(full).isLongRestDue(today: Stage.today, every: 0), "never means never")
        #expect(!ledger(full + [Stage.session(hour: 13)]).isLongRestDue(today: Stage.today, every: 4))
        #expect(!ledger(Array(full.dropLast()) + [Stage.session(hour: 13, minutes: 20)]).isLongRestDue(today: Stage.today, every: 4))
        #expect(!ledger(Array(full.dropLast()) + [Stage.session(daysAgo: 1)]).isLongRestDue(today: Stage.today, every: 4))
    }

    @Test func aSessionIsSharedOutOverItsHours() {
        let hours = ledger([Stage.session(hour: 9, minute: 45, minutes: 30, planned: 30, pause: 30)]).hours(from: Stage.today, through: Stage.today)
        // An hour long with half of it paused, so each minute of it counts for half.
        #expect(abs(hours.minutes[9] - 7.5) < 0.01)
        #expect(abs(hours.minutes[10] - 22.5) < 0.01)
        #expect(abs(hours.total - 30) < 0.01)
        #expect(hours.peak == 10)
    }

    @Test func anHourThatHappensTwiceLosesNothing() throws {
        // On 25 October 2026 Berlin goes back from three to two in the morning.
        let zone = try #require(TimeZone(identifier: "Europe/Berlin")), day = Day(2026, 10, 25)
        let start = Date(day, hour: 1, minute: 30, timeZone: zone)
        let session = Session(projectID: UUID(), startedAt: start, endedAt: start + 5_400, focused: 5_400, planned: 5_400)
        #expect(abs(Ledger(sessions: [session], timeZone: zone).hours(from: day, through: day).total - 90) < 0.01)
    }

    @Test func theBestTwoHoursAndTheBestDay() {
        let sessions = [Stage.session(hour: 9), Stage.session(hour: 10), Stage.session(daysAgo: 1, hour: 15, minutes: 40, planned: 40)]
        let read = ledger(sessions)
        #expect(read.hours(from: Stage.today - 6, through: Stage.today).best == 9)
        #expect(read.bestWeekday(from: Stage.today - 6, through: Stage.today)?.weekday == 3)
        #expect(ledger([]).bestWeekday(from: Stage.today - 6, through: Stage.today) == nil)
        #expect(ledger([]).hours(from: Stage.today, through: Stage.today).best == nil)
    }

    @Test func aCorrectedSessionKeepsItsPauseAndIsJudgedAgain() {
        let session = Stage.session(minutes: 25, planned: 25, pause: 5)
        let shorter = session.corrected(minutes: 20)
        #expect(shorter.endedAt == session.endedAt - 300)
        #expect(!shorter.isFull)
        #expect(shorter.corrected(minutes: 25).isFull)
        #expect(session.corrected(minutes: 25) == session)
        #expect(session.corrected(minutes: 0).minutes == 1)
    }

    @Test func itCannotBeCorrectedIntoTheFuture() {
        #expect(Stage.session(hour: 15, minute: 30).longest(at: Stage.now) == 30)
        #expect(Stage.session(hour: 9).longest(at: Stage.now) == 90)
        let paused = Stage.session(hour: 15, minutes: 25, pause: 10)
        #expect(paused.longest(at: Stage.now) == 50)
        #expect(paused.corrected(minutes: 50).endedAt == Stage.now)
    }

    @Test func aLengthIsCorrectedInFivesAndItsOwnIsKept() {
        #expect(Stage.session(hour: 15, minute: 11).lengths(at: Stage.now) == [5, 10, 15, 20, 25, 30, 35, 40, 45])
        #expect(Stage.session(hour: 9, minutes: 17).lengths(at: Stage.now).prefix(5) == [5, 10, 15, 17, 20])
        #expect(Stage.session(hour: 15, minute: 57, minutes: 2).lengths(at: Stage.now) == [2])
    }

    /// A note about verbs on a web site's session looks like a mistake in the app.
    @Test(arguments: 0..<24)
    func everySampleNoteIsOnItsOwnProject(hour: Int) {
        let garden = SampleGarden.make(now: Date(Stage.today, hour: hour, minute: 5, timeZone: Stage.zone), timeZone: Stage.zone)
        let written = garden.sessions.filter { !$0.note.isEmpty }.map { [garden.project($0.projectID)?.name ?? "", $0.note] }
        #expect(Set(written) == [["Thesis draft", "Chapter 3, the part about rivers"], ["Client site", "Contact page, first pass"],
                                 ["Spanish", "Verbs, again"], ["Admin", "Sent the invoice"]])
    }

    // MARK: The strip

    @Test func theStripRunsToTodayAndFoldsQuietDays() {
        let projects = [Stage.thesis, Stage.admin]
        let strip = Stretch.strip(ledger([Stage.session(daysAgo: 5), Stage.session(daysAgo: 1)]), projects: projects, today: Stage.today)
        #expect(strip.map(\.stones.count) == [1, 0, 1, 0])
        #expect(strip[1].first == Stage.today - 4 && strip[1].last == Stage.today - 2)
        #expect(strip.last?.first == Stage.today)
        #expect(Stretch.strip(ledger([]), projects: projects, today: Stage.today).isEmpty)
    }

    @Test func todayIsNeverFoldedIntoTheDaysBefore() {
        let strip = Stretch.strip(ledger([Stage.session(daysAgo: 3)]), projects: [Stage.thesis], today: Stage.today)
        #expect(strip.map(\.first) == [Stage.today - 3, Stage.today - 2, Stage.today])
    }

    @Test func oneProjectShowsOnlyItsOwn() {
        let sessions = [Stage.session(daysAgo: 1), Stage.session(Stage.admin)]
        let strip = Stretch.strip(ledger(sessions), projects: [Stage.thesis, Stage.admin], only: Stage.admin.id, today: Stage.today)
        #expect(strip.count == 1)
        #expect(strip.first?.stones.map(\.project.name) == ["Admin"])
    }

    @Test func aSessionLeftInTheFutureByTheClockIsStillShown() {
        let strip = Stretch.strip(ledger([Stage.session(daysAgo: -2)]), projects: [Stage.thesis], today: Stage.today)
        #expect(strip.last?.stones.count == 1)
    }
}
