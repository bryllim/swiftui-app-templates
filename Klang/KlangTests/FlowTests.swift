import Foundation
import Testing
@testable import Klang

/// The main flows end to end: the same app model the views use, on a real file, with every relaunch simulated by
/// building a new app on that file.
@MainActor
struct FlowTests {
    private let url = URL.temporaryDirectory.appending(path: "klang-flow-\(UUID().uuidString)/workouts.json")
    private let clock = TestClock(Fixtures.noon)

    private func launch() -> AppModel {
        let device = QuietDevice()
        return AppModel(context: AppContext(repository: FileWorkoutRepository(url: url), screen: device, alerts: device,
                                            calendar: Fixtures.calendar, now: { [clock] in clock.now }))
    }

    @Test func buildTrainRelaunchFinishDelete() async throws {
        // Build a routine.
        var app = launch()
        await app.start.load()
        #expect(app.start.state.isEmpty)
        let editor = RoutineEditorViewModel(routineID: nil, context: app.context)
        await editor.load()
        editor.add(Fixtures.squat)
        editor.changeSets(editor.items[0].id, by: -1)
        editor.name = "Squats"
        #expect(await editor.save())

        // Start it and log a set.
        await app.start.load()
        await app.startSelectedRoutine()
        var live = try #require(app.live)
        await live.load()
        live.nudgeWeight(by: 4)
        live.logSet()
        await live.waitForSaves()

        // Killed mid-rest. The session comes back by itself with the timer where it should be.
        clock.advance(50)
        app = launch()
        await app.restore()
        live = try #require(app.live)
        await live.load()
        guard case .resting(let rest) = live.phase else { Issue.record("not resting"); return }
        #expect(rest.secondsShown(at: clock.now) == 70)
        #expect(live.state.value?.weight.value == 50)

        // Finish it.
        clock.advance(70)
        live.resume()
        live.logSet()
        #expect(live.phase == .complete)
        await app.finishLive()
        #expect(app.live == nil && app.finished != nil)
        app.closeFinished()

        // It is in the log and on the chart after another launch.
        app = launch()
        await app.restore()
        #expect(app.live == nil)
        await app.log.load()
        let session = try #require(app.log.state.value?.months.first?.entries.first?.session)
        #expect(session.name == "Squats" && session.volumeInKilograms == 800 && session.duration == 120)
        await app.progress.load()
        #expect(app.progress.points.count == 1)

        // Edit the routine; the session keeps what was done.
        let id = try #require(session.routineID)
        let edit = RoutineEditorViewModel(routineID: id, context: app.context)
        await edit.load()
        edit.name = "Leg day"
        #expect(await edit.save())
        #expect(try await app.context.repository.sessions().first?.name == "Squats")

        // Delete both, and they stay deleted.
        #expect(await SessionReportViewModel(sessionID: session.id, context: app.context).delete())
        #expect(await edit.delete())
        app = launch()
        await app.start.load()
        await app.log.load()
        #expect(app.start.state.isEmpty && app.log.state.isEmpty)
    }

    @Test func throwingASessionAwayLeavesNoTrace() async throws {
        let app = launch()
        try await app.context.repository.save(Fixtures.routine())
        await app.start.load()
        await app.startSelectedRoutine()
        let live = try #require(app.live)
        await live.load()
        live.logSet()
        await app.discardLive()
        #expect(app.live == nil)
        #expect(try await app.context.repository.activeSession() == nil)
        #expect(try await app.context.repository.sessions().isEmpty)
    }

    @Test func leavingASessionKeepsIt() async throws {
        let app = launch()
        try await app.context.repository.save(Fixtures.routine())
        await app.start.load()
        await app.startSelectedRoutine()
        let live = try #require(app.live)
        await live.load()
        live.nudgeReps(by: 2)
        await app.leaveLive()
        #expect(app.live == nil)
        await app.start.load()
        #expect(app.start.state.value?.active?.reps == 7)
    }
}
