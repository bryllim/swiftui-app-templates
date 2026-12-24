import Foundation
import Testing
@testable import Klang

struct PersistenceTests {
    private let url = URL.temporaryDirectory.appending(path: "klang-\(UUID().uuidString)/workouts.json")

    @Test func everythingSurvivesARelaunch() async throws {
        let first = FileWorkoutRepository(url: url)
        let routine = Fixtures.routine()
        let session = Fixtures.session(Fixtures.noon, routine: routine, [Fixtures.set(225, 5, unit: .pounds)])
        var active = SessionPlanner.begin(routine, sessions: [], preferences: Preferences(), now: Fixtures.noon)
        active.rest = RestTimer(startedAt: Fixtures.noon, duration: 90)
        try await first.save(routine)
        try await first.save(session)
        try await first.add(.custom(named: "Zercher squat", equipment: .barbell))
        try await first.saveActive(active)
        try await first.save(Preferences(unit: .pounds))

        let second = FileWorkoutRepository(url: url)
        #expect(try await second.routines() == [routine])
        #expect(try await second.sessions() == [session])
        #expect(try await second.exercises().last?.name == "Zercher squat")
        #expect(try await second.activeSession() == active)
        #expect(try await second.preferences().unit == .pounds)

        try await second.deleteSession(id: session.id)
        try await second.deleteRoutine(id: routine.id)
        try await second.saveActive(nil)
        let third = FileWorkoutRepository(url: url)
        #expect(try await third.sessions().isEmpty)
        #expect(try await third.routines().isEmpty)
        #expect(try await third.activeSession() == nil)
    }

    @Test func seedsOnceAndNeverAgain() async throws {
        let seed: @Sendable () -> WorkoutData = { WorkoutData(routines: [Fixtures.routine()]) }
        let first = FileWorkoutRepository(url: url, seed: seed)
        let id = try #require(try await first.routines().first?.id)
        try await first.deleteRoutine(id: id)
        #expect(try await FileWorkoutRepository(url: url, seed: seed).routines().isEmpty)
    }

    @Test func anUnreadableFileIsReportedAndLeftAlone() async throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let junk = Data("not json".utf8)
        try junk.write(to: url)
        let repository = FileWorkoutRepository(url: url)
        await #expect(throws: RepositoryError.unreadable) { try await repository.sessions() }
        await #expect(throws: RepositoryError.unreadable) { try await repository.save(Fixtures.routine()) }
        #expect(try Data(contentsOf: url) == junk)
    }

    @Test func savingTwiceReplaces() async throws {
        let repository = FileWorkoutRepository(url: url)
        var routine = Fixtures.routine()
        try await repository.save(routine)
        routine.name = "Renamed"
        try await repository.save(routine)
        #expect(try await repository.routines().map(\.name) == ["Renamed"])
    }

    @Test func seedIsBelievable() {
        let data = SeedData.make(now: Fixtures.noon, calendar: Fixtures.calendar)
        #expect(data.sessions.count > 50)
        #expect(data.sessions.allSatisfy { $0.startedAt < Fixtures.noon && $0.duration > 600 && $0.duration < 7200 })
        #expect(data.sessions == data.sessions.sorted { $0.startedAt > $1.startedAt })
        #expect(data.sessions.flatMap(\.allSets).contains { !$0.madeTarget })
    }
}
