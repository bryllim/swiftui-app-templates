import Foundation
import Testing
@testable import Basalt

/// Time is worked out from dates. These hold it to that.
struct RunningTests {
    private let project = UUID()
    private let start = Date(Day(2026, 3, 12), hour: 23, minute: 50, timeZone: .gmt)

    private func focus(_ minutes: Double = 25) -> Running {
        Running(kind: .focus(project), planned: minutes * 60, startedAt: start)
    }

    @Test func aPauseIsNotCounted() {
        var running = focus()
        running.pause(at: start + 300)
        #expect(running.elapsed(at: start + 4_000) == 300)
        #expect(running.endsAt == nil)
        running.resume(at: start + 4_000)
        #expect(running.elapsed(at: start + 4_060) == 360)
        #expect(running.endsAt == start + 1_500 + 3_700)
    }

    @Test func oneThatRanOutWhileAwayEndedWhenItRanOut() throws {
        let session = try #require(focus().session(endedAt: start + 9 * 3_600))
        #expect(session.endedAt == start + 1_500)
        #expect(session.focused == 1_500)
        #expect(session.isFull)
    }

    @Test func aClockSetBackNeverMakesItNegative() {
        var running = focus()
        #expect(running.elapsed(at: start - 3_600) == 0)
        running.pause(at: start - 3_600)
        #expect(running.elapsed(at: start) == 0)
        running.resume(at: start - 7_200)
        #expect(running.elapsed(at: start + 60) == 60)
    }

    @Test func lessThanARingIsNotKept() {
        #expect(focus().session(endedAt: start + 59) == nil)
        #expect(focus().session(endedAt: start + 60)?.minutes == 1)
    }

    @Test func endedEarlyIsKeptButNotFull() throws {
        let session = try #require(focus().session(endedAt: start + 14 * 60 + 20))
        #expect(session.minutes == 14)
        #expect(!session.isFull)
    }

    @Test func pastMidnightItBelongsToTheDayItBegan() throws {
        let session = try #require(focus().session(endedAt: start + 1_500))
        let ledger = Ledger(sessions: [session], timeZone: .gmt)
        #expect(ledger.minutes(on: Day(2026, 3, 12)) == 25)
        #expect(ledger.minutes(on: Day(2026, 3, 13)) == 0)
        #expect(ledger.streak(today: Day(2026, 3, 13)) == 1)
    }

    @Test func everyFourthFullSessionEarnsALongBreak() {
        let day = Day(2026, 3, 12)
        let sessions = (0..<4).map { index in
            let at = Date(day, hour: 9 + index, timeZone: .gmt)
            return Session(projectID: project, startedAt: at, endedAt: at + 1_500, focused: 1_500, planned: 1_500)
        }
        #expect(Ledger(sessions: sessions, timeZone: .gmt).isLongRestDue(today: day, every: 4))
        #expect(!Ledger(sessions: Array(sessions.prefix(3)), timeZone: .gmt).isLongRestDue(today: day, every: 4))
    }

    @Test func theDialCrossesTheTopWithoutJumping() {
        var dial = MinuteDial(minutes: 25)
        dial.turn(to: 354)
        dial.turn(to: 6)
        dial.release()
        #expect(dial.minutes == 26)
    }
}
