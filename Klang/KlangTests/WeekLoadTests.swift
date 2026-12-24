import Foundation
import Testing
@testable import Klang

struct WeekLoadTests {
    private func week(_ sessions: [Session]) -> WeekLoad {
        WeekLoad(sessions: sessions, now: Fixtures.noon, calendar: Fixtures.calendar)
    }

    private func session(daysAgo days: Double, _ kilograms: Double, exercise: Exercise = Fixtures.squat) -> Session {
        Fixtures.session(Fixtures.noon.addingTimeInterval(-days * 86_400), exercise: exercise, [Fixtures.set(kilograms, 5)])
    }

    @Test func nothingLoggedIsAnEmptyScale() {
        let week = week([])
        #expect(week.total == 0 && week.reading == 0 && week.effort == 0)
        #expect(week.shares.isEmpty && week.usual == nil && week.change == nil)
    }

    @Test func onlyTheLastSevenDaysCount() {
        #expect(week([session(daysAgo: 1, 100), session(daysAgo: 6.9, 100), session(daysAgo: 7.1, 100)]).total == 1_000)
    }

    @Test func usualIsTheWeeklyAverageOfTheFourWeeksBefore() {
        let week = week([session(daysAgo: 1, 100)] + [8, 15, 22, 29].map { session(daysAgo: $0, 80) } + [session(daysAgo: 40, 500)])
        #expect(week.usual == 400)
        #expect(abs((week.change ?? 0) - 0.25) < 0.0001)
    }

    @Test func groupsComeHeaviestFirst() {
        let bench = Exercise(id: "bench-press", name: "Bench press", equipment: .barbell)
        let week = week([session(daysAgo: 1, 60, exercise: bench), session(daysAgo: 2, 100)])
        #expect(week.shares.map(\.group) == [.legs, .chest])
    }

    @Test func aHugeWeekStaysOnTheScale() {
        let week = week([session(daysAgo: 1, 400), session(daysAgo: 10, 10)])
        #expect(week.reading < 1 && week.effort <= 1)
    }

    @Test func everyBuiltInLiftHasAGroup() {
        for exercise in Exercise.library { #expect(exercise.muscleGroup != .other, "\(exercise.name)") }
        #expect(Exercise(id: UUID().uuidString, name: "Mine", equipment: .barbell).muscleGroup == .other)
    }
}
