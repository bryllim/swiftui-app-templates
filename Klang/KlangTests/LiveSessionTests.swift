import Foundation
import Testing
@testable import Klang

@MainActor
struct LiveSessionTests {
    private let history = [Fixtures.session(Fixtures.date(2026, 5, 13), [Fixtures.set(100, 5), Fixtures.set(100, 4)])]

    private func started(_ routine: Routine = Fixtures.routine(), history: [Session]? = nil) async -> (LiveSessionViewModel, Bench) {
        let sessions = history ?? self.history
        var data = WorkoutData(routines: [routine], sessions: sessions)
        data.active = SessionPlanner.begin(routine, sessions: sessions, preferences: Preferences(), now: Fixtures.noon)
        let bench = Bench(data)
        let model = LiveSessionViewModel(context: bench.context)
        await model.load()
        return (model, bench)
    }

    @Test func opensOnLastTimesWeight() async {
        let (model, bench) = await started(history: [Fixtures.session(Fixtures.date(2026, 5, 13), [Fixtures.set(112.5, 5)])])
        #expect(model.state.value?.weight == Weight(112.5, .kilograms))
        #expect(model.state.value?.reps == 5)
        #expect(model.standing == .level)
        #expect(bench.device.isAwake)
    }

    @Test func dialsMoveAndTheStandingFollows() async {
        let (model, _) = await started()
        model.nudgeWeight(by: 1)
        #expect(model.state.value?.weight.value == 102.5 && model.standing == .ahead)
        model.nudgeWeight(by: -3)
        #expect(model.standing == .behind)
        model.nudgeReps(by: -40)
        #expect(model.state.value?.reps == 0)
    }

    @Test func loggingASetStartsRestAndTheDatesEndIt() async {
        let (model, bench) = await started()
        model.logSet()
        #expect(model.setNumber == 2)
        guard case .resting(let rest) = model.phase else { Issue.record("not resting"); return }
        #expect(rest.duration == 90)
        // A second press on the way to the timer must not log twice.
        model.logSet()
        #expect(model.current?.sets.count == 1)
        bench.clock.advance(89)
        model.resume()
        #expect(model.phase == .resting(rest))
        bench.clock.advance(1)
        model.resume()
        #expect(model.phase == .lifting && model.restsFinished == 1)
    }

    @Test func aRestThatEndedWhileTheAppWasGoneIsOverOnRelaunch() async {
        let (model, bench) = await started()
        model.logSet()
        await model.waitForSaves()
        bench.clock.advance(3600)
        let relaunched = LiveSessionViewModel(context: bench.context)
        await relaunched.load()
        #expect(relaunched.phase == .lifting)
        #expect(relaunched.setNumber == 2)
    }

    @Test func aRestStillRunningCarriesOnFromTheRightSecond() async {
        let (model, bench) = await started()
        model.logSet()
        await model.waitForSaves()
        bench.clock.advance(30)
        let relaunched = LiveSessionViewModel(context: bench.context)
        await relaunched.load()
        guard case .resting(let rest) = relaunched.phase else { Issue.record("not resting"); return }
        #expect(rest.secondsShown(at: bench.clock.now) == 60)
    }

    @Test func adjustingRest() async {
        let (model, bench) = await started()
        model.logSet()
        model.adjustRest(by: 15)
        guard case .resting(let rest) = model.phase else { Issue.record("not resting"); return }
        #expect(rest.secondsShown(at: bench.clock.now) == 105)
        for _ in 0..<8 { model.adjustRest(by: -15) }
        #expect(model.phase == .lifting)
    }

    @Test func movesThroughTheRoutineAndEndsComplete() async {
        let (model, _) = await started(Fixtures.routine(sets: 2, rest: 0))
        model.logSet()
        model.logSet()
        #expect(model.current?.exercise == Fixtures.pullUp)
        #expect(model.state.value?.reps == 8 && model.state.value?.weight.isZero == true)
        model.logSet()
        #expect(model.phase == .complete)
        model.addSet()
        #expect(model.phase == .lifting && model.setNumber == 2)
    }

    @Test func undoPutsTheNumbersBackOnTheDials() async {
        let (model, bench) = await started(Fixtures.routine(sets: 1))
        model.nudgeWeight(by: 2)
        model.logSet()
        #expect(model.current?.exercise == Fixtures.pullUp)
        bench.clock.advance(5)
        model.undoLastSet()
        #expect(model.current?.exercise == Fixtures.squat && model.setNumber == 1)
        #expect(model.state.value?.weight.value == 105 && model.phase == .lifting)
        #expect(!model.canUndo)
    }

    @Test func aRecordIsAnnouncedAndThenCleared() async {
        let (model, _) = await started()
        model.nudgeWeight(by: 2)
        model.logSet()
        #expect(model.freshRecords == [.heaviest, .estimatedMax])
        #expect(model.recordText == "Heaviest ever: 105 kg")
        model.endRest()
        #expect(model.recordText == nil)
    }

    @Test func finishingFilesOnlyWhatWasDone() async throws {
        let (model, bench) = await started()
        bench.clock.advance(600)
        model.logSet()
        let id = try #require(await model.finish())
        let saved = try #require(await bench.repository.data.sessions.first { $0.id == id })
        #expect(saved.exercises.map(\.exercise) == [Fixtures.squat])
        #expect(saved.duration == 600)
        #expect(await bench.repository.data.active == nil)
        #expect(!bench.device.isAwake)
    }

    @Test func finishingWithNothingDoneFilesNothing() async {
        let (model, bench) = await started()
        #expect(await model.finish() == nil)
        #expect(await bench.repository.data.sessions.count == 1)
        #expect(model.state.isEmpty)
    }

    @Test func aFailedFinishKeepsTheSessionAndCanBeRetried() async {
        let (model, bench) = await started()
        model.logSet()
        await model.waitForSaves()
        await bench.repository.behave(.failing)
        #expect(await model.finish() == nil)
        #expect(model.notice != nil && model.state.value != nil)
        await bench.repository.behave(.normal)
        #expect(await model.finish() != nil)
    }

    @Test func aSetThatCouldNotBeSavedGoesWithTheNextOne() async {
        let (model, bench) = await started(Fixtures.routine(sets: 3, rest: 0))
        await bench.repository.behave(.failing)
        model.logSet()
        await model.waitForSaves()
        #expect(model.notice != nil && model.current?.sets.count == 1)
        await bench.repository.behave(.normal)
        model.logSet()
        await model.waitForSaves()
        #expect(model.notice == nil)
        #expect(await bench.repository.data.active?.session.allSets.count == 2)
    }

    @Test func alertsAreOnlyScheduledWhenAskedFor() async {
        var data = WorkoutData(routines: [Fixtures.routine()])
        data.preferences.alertsWhenRestEnds = true
        data.active = SessionPlanner.begin(data.routines[0], sessions: [], preferences: data.preferences, now: Fixtures.noon)
        let bench = Bench(data)
        let model = LiveSessionViewModel(context: bench.context)
        await model.load()
        model.logSet()
        #expect(bench.device.scheduledFor == Fixtures.noon.addingTimeInterval(90))
        model.endRest()
        #expect(bench.device.scheduledFor == nil)
        let (quiet, quietBench) = await started()
        quiet.logSet()
        #expect(quietBench.device.scheduledFor == nil)
    }
}
