import Foundation
import Testing
@testable import Klang

@MainActor
struct StartTests {
    @Test func offersTheRoutineAfterTheLastOne() {
        let routines = [Fixtures.routine("A"), Fixtures.routine("B"), Fixtures.routine("C")]
        func next(after index: Int) -> String? {
            StartViewModel.nextUp(routines: routines, sessions: [Fixtures.session(Fixtures.noon, routine: routines[index], [])])?.name
        }
        #expect(next(after: 0) == "B" && next(after: 2) == "A")
        #expect(StartViewModel.nextUp(routines: routines, sessions: [])?.name == "A")
        // The last session's routine has since been deleted.
        #expect(StartViewModel.nextUp(routines: routines, sessions: [Fixtures.session(Fixtures.noon, routine: Fixtures.routine("Gone"), [])])?.name == "A")
    }

    @Test func beginStoresTheSessionBeforeItOpens() async {
        let bench = Bench(WorkoutData(routines: [Fixtures.routine()]))
        let app = AppModel(context: bench.context)
        await app.start.load()
        await app.startSelectedRoutine()
        #expect(app.live != nil)
        #expect(await bench.repository.data.active?.session.name == "Heavy")
    }

    @Test func aFreshSessionReopensAndAStaleOneWaits() async {
        var data = WorkoutData(routines: [Fixtures.routine()])
        data.active = SessionPlanner.begin(data.routines[0], sessions: [], preferences: Preferences(), now: Fixtures.noon)
        let bench = Bench(data)
        let fresh = AppModel(context: bench.context)
        bench.clock.advance(1800)
        await fresh.restore()
        #expect(fresh.live != nil)
        bench.clock.advance(5 * 3600)
        let stale = AppModel(context: bench.context)
        await stale.restore()
        await stale.start.load()
        #expect(stale.live == nil && stale.start.state.value?.active != nil)
        await stale.start.discardActive()
        #expect(stale.start.state.value?.active == nil)
    }
}

@MainActor
struct EditorTests {
    private func editor(_ data: WorkoutData, id: Routine.ID?) async -> (RoutineEditorViewModel, Bench) {
        let bench = Bench(data)
        let model = RoutineEditorViewModel(routineID: id, context: bench.context)
        await model.load()
        return (model, bench)
    }

    @Test func createsARoutine() async {
        let (model, bench) = await editor(WorkoutData(), id: nil)
        #expect(!model.canSave && model.missing == "Add a lift first")
        model.add(Fixtures.squat)
        #expect(model.missing == "Give it a name first")
        model.name = "  Legs "
        #expect(model.canSave)
        #expect(await model.save())
        #expect(await bench.repository.data.routines.map(\.name) == ["Legs"])
    }

    @Test func editsInPlaceAndTracksChanges() async {
        let routines = [Fixtures.routine("A"), Fixtures.routine("B")]
        let (model, bench) = await editor(WorkoutData(routines: routines), id: routines[0].id)
        #expect(!model.hasChanges)
        let first = model.items[0].id
        model.changeSets(first, by: 1)
        model.changeRest(first, by: 2)
        model.changeWeight(first, by: 1)
        #expect(model.hasChanges)
        #expect(await model.save())
        let saved = await bench.repository.data.routines
        #expect(saved.map(\.name) == ["A", "B"])
        #expect(saved[0].items[0].sets == 3 && saved[0].items[0].rest == 120 && saved[0].items[0].startingWeight.value == 102.5)
    }

    @Test func numbersStayInRange() async {
        let routine = Fixtures.routine()
        let (model, _) = await editor(WorkoutData(routines: [routine]), id: routine.id)
        let id = model.items[0].id
        model.changeSets(id, by: -50)
        model.changeReps(id, by: 500)
        model.changeRest(id, by: 500)
        #expect(model.items[0].sets == 1 && model.items[0].reps == 50 && model.items[0].rest == 595)
    }

    @Test func reordersAndRemoves() async {
        let routine = Fixtures.routine()
        let (model, _) = await editor(WorkoutData(routines: [routine]), id: routine.id)
        let (squat, pullUp) = (model.items[0].id, model.items[1].id)
        model.move(pullUp, by: -1)
        #expect(model.items.map(\.id) == [pullUp, squat])
        model.move(pullUp, by: -9)
        #expect(model.items.map(\.id) == [pullUp, squat])
        model.remove(squat)
        model.remove(pullUp)
        #expect(model.state.isEmpty)
    }

    @Test func addsAnExerciseThatIsNotInTheLibrary() async {
        let (model, bench) = await editor(WorkoutData(), id: nil)
        model.query = "back SQUAT"
        #expect(model.newExerciseName == nil && model.matches.count == 1)
        model.query = "Zercher squat"
        #expect(model.newExerciseName == "Zercher squat" && model.matches.isEmpty)
        #expect(await model.createExercise(equipment: .barbell))
        #expect(model.items.first?.exercise.name == "Zercher squat")
        #expect(await bench.repository.data.customExercises.count == 1)
    }

    @Test func aFailedSaveKeepsTheEdits() async {
        let (model, bench) = await editor(WorkoutData(), id: nil)
        model.add(Fixtures.squat)
        model.name = "Legs"
        await bench.repository.behave(.failing)
        #expect(await !model.save())
        #expect(model.notice != nil && model.items.count == 1 && model.canSave)
    }
}

@MainActor
struct ProgressTests {
    private func model() async -> ProgressViewModel {
        let sessions = [
            Fixtures.session(Fixtures.date(2025, 9, 1), [Fixtures.set(90, 5)]),
            Fixtures.session(Fixtures.date(2026, 5, 1), [Fixtures.set(100, 5), Fixtures.set(100, 3)]),
            Fixtures.session(Fixtures.date(2026, 5, 8), [Fixtures.set(110, 5)])
        ]
        let model = ProgressViewModel(context: Bench(WorkoutData(sessions: sessions)).context)
        await model.load()
        return model
    }

    @Test func chartsTheBestSetOfEachSession() async throws {
        let model = await model()
        #expect(model.points.count == 3)
        #expect(model.points.map(\.isRecord) == [false, true, true])
        #expect(abs(try #require(model.focused).kilograms - 128.333) < 0.01)
        #expect(abs(try #require(model.change) - 23.333) < 0.01)
        model.show(.volume)
        #expect(model.points.map(\.kilograms) == [450, 800, 550])
    }

    @Test func rangeAndScrubbing() async {
        let model = await model()
        model.scrub(to: 0)
        #expect(model.focused?.date == Fixtures.date(2025, 9, 1))
        model.scrub(to: 99)
        #expect(model.scrubbedIndex == 2)
        model.show(.eightWeeks)
        #expect(model.points.count == 2 && model.scrubbedIndex == nil)
    }

    @Test(arguments: [[100.0], [119, 121, 118, 125, 140], [140, 110], [17800, 9000, 16735]])
    func theAxisAlwaysHasALabelOnTheChart(values: [Double]) {
        let points = values.enumerated().map { index, value in
            ProgressPoint(id: UUID(), date: Fixtures.noon.addingTimeInterval(Double(index) * 86_400), kilograms: value,
                          bestSet: Fixtures.set(value, 5), isRecord: false)
        }
        for unit in WeightUnit.allCases {
            for fromZero in [false, true] {
                let scale = PlotScale(points: points, unit: unit, fromZero: fromZero)
                #expect(!scale.ticks.isEmpty && scale.fineTicks.count > scale.ticks.count)
                #expect((scale.ticks + scale.fineTicks).allSatisfy { (0...1).contains(scale.share(of: $0)) })
                #expect(points.allSatisfy { (0...1).contains(scale.share(of: Weight($0.kilograms, .kilograms).value(in: unit))) })
                #expect(!fromZero || scale.low == 0)
            }
        }
    }

    @Test func axisStepsAreReadable() {
        #expect(PlotScale.niceStep(7) == 10 && PlotScale.niceStep(2.1) == 2.5 && PlotScale.niceStep(180) == 200)
    }

    @Test func timeRunsEvenlyAlongTheAxis() {
        let axis = PlotCalendar(dates: [Fixtures.date(2026, 4, 20), Fixtures.date(2026, 5, 20)], calendar: Fixtures.calendar)
        #expect(axis.share(of: Fixtures.date(2026, 4, 20)) == 0 && axis.share(of: Fixtures.date(2026, 5, 20)) == 1)
        #expect(abs(axis.share(of: Fixtures.date(2026, 5, 5)) - 0.5) < 0.001)
        #expect(axis.months.map(\.start) == [Fixtures.date(2026, 5, 1, 0)] && axis.weeks.count == 4)
        // One session has no length of its own, and still has to land somewhere.
        #expect(PlotCalendar(dates: [Fixtures.noon], calendar: Fixtures.calendar).share(of: Fixtures.noon) == 1)
    }
}

@MainActor
struct LogTests {
    private func log() async throws -> (LogViewModel, Bench) {
        let bench = Bench(WorkoutData(sessions: [Fixtures.session(Fixtures.date(2026, 5, 8), [Fixtures.set(110, 5)]),
                                                 Fixtures.session(Fixtures.date(2026, 5, 1), [Fixtures.set(100, 5)])]))
        let model = LogViewModel(context: bench.context)
        await model.load()
        return (model, bench)
    }

    @Test func measuresEverySessionAgainstTheBiggest() async throws {
        let (model, _) = try await log()
        let content = try #require(model.state.value)
        #expect(content.mostKilograms == 550 && content.months[0].volumeInKilograms == 1050)
        #expect(content.months[0].entries.map { content.recordCounts[$0.id] } == [1, 0])
    }

    @Test func undoPutsADeletedSessionBackWhereItWas() async throws {
        let (model, bench) = try await log()
        let before = await bench.repository.data.sessions
        #expect(await model.delete(before[0].id))
        #expect(await bench.repository.data.sessions == [before[1]])
        #expect(model.deleted == before[0])
        #expect(await model.undoDelete())
        #expect(await bench.repository.data.sessions == before)
        #expect(model.deleted == nil && model.state.value?.months[0].entries.count == 2)
    }

    @Test func deletingTheLastOneEmptiesTheLogAndCanStillBeUndone() async throws {
        let (model, bench) = try await log()
        for session in await bench.repository.data.sessions { #expect(await model.delete(session.id)) }
        #expect(model.state.isEmpty)
        #expect(await model.undoDelete())
        #expect(model.state.value?.months[0].entries.count == 1)
    }

    @Test func aFailedDeleteOrUndoLosesNothing() async throws {
        let (model, bench) = try await log()
        let first = await bench.repository.data.sessions[0].id
        await bench.repository.behave(.failing)
        #expect(await !model.delete(first))
        #expect(model.notice != nil && model.deleted == nil && model.state.value != nil)
        await bench.repository.behave(.normal)
        #expect(await model.delete(first))
        #expect(model.notice == nil)
        await bench.repository.behave(.failing)
        #expect(await !model.undoDelete())
        // Still there to try again.
        #expect(model.notice != nil && model.deleted?.id == first)
        model.forgetDeleted()
        #expect(model.notice == nil && model.deleted == nil)
    }
}

@MainActor
struct SettingsTests {
    @Test func emptyUntilASetIsLoggedAndStillUsable() async {
        let bench = Bench()
        let model = SettingsViewModel(context: bench.context)
        await model.load()
        #expect(model.state.isEmpty)
        await model.setUnit(.pounds)
        #expect(model.state.isEmpty && model.preferences.unit == .pounds)
        #expect(await bench.repository.data.preferences.unit == .pounds)
        await model.load()
        #expect(model.state.isEmpty && model.preferences.unit == .pounds)
    }

    @Test func theFirstSetOfAnUnfinishedSessionCounts() async throws {
        var active = SessionPlanner.begin(Fixtures.routine(), sessions: [], preferences: Preferences(), now: Fixtures.noon)
        let bench = Bench()
        let model = SettingsViewModel(context: bench.context)
        try await bench.repository.saveActive(active)
        await model.load()
        #expect(model.state.isEmpty)
        active.session.exercises[0].sets = [Fixtures.set(100, 5)]
        try await bench.repository.saveActive(active)
        await model.load()
        #expect(model.state.value == Preferences())
    }

    @Test func refusedNotificationsStayOffAndSayWhy() async {
        let bench = Bench()
        bench.device.grantsPermission = false
        let model = SettingsViewModel(context: bench.context)
        await model.load()
        await model.setAlerts(true)
        #expect(model.preferences.alertsWhenRestEnds == false && model.notice != nil)
    }

    @Test func eachUnitRemembersItsOwnBar() async {
        let bench = Bench()
        let model = SettingsViewModel(context: bench.context)
        await model.load()
        await model.setBar(Weight(15, .kilograms))
        await model.setUnit(.pounds)
        #expect(model.preferences.bar == Weight(45, .pounds))
        await model.setUnit(.kilograms)
        #expect(await bench.repository.data.preferences.bar == Weight(15, .kilograms))
    }

    @Test func restForNewLiftsStaysInRangeAndIsUsed() async {
        let bench = Bench()
        let model = SettingsViewModel(context: bench.context)
        await model.load()
        await model.changeRest(by: -2)
        let editor = RoutineEditorViewModel(routineID: nil, context: bench.context)
        await editor.load()
        #expect(editor.summary == nil && !editor.isPlanned(Fixtures.squat))
        editor.add(Fixtures.squat)
        #expect(editor.items[0].rest == 90 && editor.isPlanned(Fixtures.squat) && editor.summary != nil)
        await model.changeRest(by: -99)
        #expect(model.preferences.restForNewLifts == 0)
        await model.changeRest(by: 99)
        #expect(await bench.repository.data.preferences.restForNewLifts == 595)
    }

    @Test func preferencesFromBeforeASettingExistedStillOpen() throws {
        let old = try JSONDecoder().decode(Preferences.self, from: Data(#"{"alertsWhenRestEnds":true}"#.utf8))
        #expect(old.alertsWhenRestEnds && old.restForNewLifts == 120 && old.bar == Weight(20, .kilograms))
    }

    @Test func aFailedChangeGoesBack() async {
        let bench = Bench()
        let model = SettingsViewModel(context: bench.context)
        await model.load()
        await bench.repository.behave(.failing)
        await model.setUnit(.pounds)
        #expect(model.preferences.unit == .kilograms && model.notice != nil)
    }
}
