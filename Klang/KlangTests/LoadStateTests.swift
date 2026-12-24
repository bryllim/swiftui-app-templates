import Foundation
import Testing
@testable import Klang

/// Every screen's view model through the same machine: loading, then empty, loaded or failed, and back again
/// after a retry.
@MainActor
struct LoadStateTests {
    private var trained: WorkoutData {
        let routine = Fixtures.routine()
        var data = WorkoutData(routines: [routine])
        data.sessions = [Fixtures.session(Fixtures.date(2026, 5, 13), routine: routine, [Fixtures.set(100, 5)])]
        data.active = SessionPlanner.begin(routine, sessions: data.sessions, preferences: Preferences(), now: Fixtures.noon)
        return data
    }

    /// Runs one model through loaded, empty, and failed then recovered.
    private func walk<Model: Sendable, Value>(
        _ make: (AppContext, WorkoutData) -> Model, state: (Model) -> LoadState<Value>, load: @MainActor (Model) async -> Void
    ) async {
        let full = Bench(trained)
        let loaded = make(full.context, trained)
        #expect(state(loaded).isLoading)
        await load(loaded)
        #expect(state(loaded).value != nil)

        let empty = make(Bench().context, WorkoutData())
        await load(empty)
        #expect(state(empty).isEmpty)

        let data = trained
        let broken = Bench(data, behaviour: .failing)
        let failed = make(broken.context, data)
        await load(failed)
        #expect(state(failed).failure == .damaged)
        await load(failed)
        #expect(state(failed).failure != nil)
        await broken.repository.behave(.normal)
        await load(failed)
        #expect(state(failed).value != nil)
    }

    @Test func start() async {
        await walk({ context, _ in StartViewModel(context: context) }, state: \.state, load: { await $0.load() })
    }

    @Test func log() async {
        await walk({ context, _ in LogViewModel(context: context) }, state: \.state, load: { await $0.load() })
    }

    @Test func progress() async {
        await walk({ context, _ in ProgressViewModel(context: context) }, state: \.state, load: { await $0.load() })
    }

    @Test func live() async {
        await walk({ context, _ in LiveSessionViewModel(context: context) }, state: \.state, load: { await $0.load() })
    }

    @Test func settings() async {
        await walk({ context, _ in SettingsViewModel(context: context) }, state: \.state, load: { await $0.load() })
    }

    @Test func report() async throws {
        let data = trained
        let id = try #require(data.sessions.first?.id)
        let bench = Bench(data)
        let model = SessionReportViewModel(sessionID: id, context: bench.context)
        await model.load()
        #expect(model.state.value?.session.id == id)
        let missing = SessionReportViewModel(sessionID: UUID(), context: bench.context)
        await missing.load()
        #expect(missing.state.isEmpty)
        await bench.repository.behave(.failing)
        let failed = SessionReportViewModel(sessionID: id, context: bench.context)
        await failed.load()
        #expect(failed.state.failure != nil)
        await bench.repository.behave(.normal)
        await failed.load()
        #expect(failed.state.value != nil)
    }

    @Test func editor() async throws {
        let data = trained
        let bench = Bench(data, behaviour: .failing)
        let model = RoutineEditorViewModel(routineID: data.routines.first?.id, context: bench.context)
        #expect(model.state.isLoading)
        await model.load()
        #expect(model.state.failure != nil)
        await bench.repository.behave(.normal)
        await model.load()
        #expect(model.items.count == 2)
        let fresh = RoutineEditorViewModel(routineID: nil, context: bench.context)
        await fresh.load()
        #expect(fresh.state.isEmpty)
    }

    @Test func slowLoadsShowLoadingThenContent() async {
        let bench = Bench(trained, behaviour: .slow(.milliseconds(30)))
        let model = LogViewModel(context: bench.context)
        let task = Task { await model.load() }
        await Task.yield()
        #expect(model.state.isLoading)
        await task.value
        #expect(model.state.value != nil)
    }

    @Test func leavingAScreenMidLoadIsNotAnError() async {
        let model = LogViewModel(context: Bench(trained, behaviour: .stalled).context)
        let task = Task { await model.load() }
        await Task.yield()
        task.cancel()
        await task.value
        #expect(model.state.isLoading)
    }
}
