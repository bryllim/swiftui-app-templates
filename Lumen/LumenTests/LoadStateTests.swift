import Foundation
import Testing
@testable import Lumen

/// Every screen's view model through loading, empty, loaded, failed and retry.
@MainActor
struct LoadStateTests {
    private struct Subject {
        var load: () async -> Void
        var retry: () async -> Void
        var isLoading: () -> Bool
        var isEmpty: () -> Bool
        var isLoaded: () -> Bool
        var hasFailed: () -> Bool
    }

    enum Screen: String, CaseIterable, Sendable { case home, detail, year, day, settings, arrange, form }

    private let habit = Stage.habit(lit: [1, 2])

    private func subject(_ screen: Screen, _ repository: MockHabitRepository) -> Subject {
        func wrap<Value>(_ state: @escaping () -> LoadState<Value>, _ load: @escaping () async -> Void,
                         _ retry: @escaping () async -> Void) -> Subject {
            Subject(load: load, retry: retry, isLoading: { state().isLoading }, isEmpty: { state().isEmpty },
                    isLoaded: { state().value != nil }, hasFailed: { state().failure != nil })
        }
        switch screen {
        case .home:
            let model = HomeViewModel(repository: repository, time: Stage.time)
            return wrap({ model.state }, model.load, model.retry)
        case .detail:
            let model = HabitDetailViewModel(habitID: habit.id, repository: repository, time: Stage.time)
            return wrap({ model.state }, model.load, model.retry)
        case .year:
            let model = YearViewModel(repository: repository, time: Stage.time)
            return wrap({ model.state }, model.load, model.retry)
        case .day:
            let model = DayViewModel(day: Stage.today - 1, repository: repository, time: Stage.time)
            return wrap({ model.state }, model.load, model.retry)
        case .settings:
            let model = SettingsViewModel(repository: repository, time: Stage.time)
            return wrap({ model.state }, model.load, model.retry)
        case .arrange:
            let model = ArrangeViewModel(repository: repository)
            return wrap({ model.state }, model.load, model.retry)
        case .form:
            let model = HabitFormViewModel(mode: .edit(habit.id), repository: repository, time: Stage.time)
            return wrap({ model.state }, model.load, model.retry)
        }
    }

    @Test(arguments: Screen.allCases)
    func loadsWhatIsThere(screen: Screen) async {
        let subject = subject(screen, Stage.repository([habit]))
        #expect(subject.isLoading())
        await subject.load()
        #expect(subject.isLoaded())
    }

    @Test(arguments: Screen.allCases)
    func saysWhenThereIsNothing(screen: Screen) async {
        let subject = subject(screen, Stage.repository([]))
        await subject.load()
        #expect(subject.isEmpty())
    }

    @Test(arguments: Screen.allCases)
    func failsThenRecoversOnRetry(screen: Screen) async {
        let subject = subject(screen, Stage.repository([habit], .failingReads(2)))
        await subject.load()
        #expect(subject.hasFailed())
        await subject.retry()
        #expect(subject.hasFailed())
        await subject.retry()
        #expect(subject.isLoaded())
    }

    @Test(arguments: Screen.allCases)
    func staysLoadingWhileStorageIsSlowAndSurvivesCancellation(screen: Screen) async {
        let subject = subject(screen, Stage.repository([habit], .stalled))
        let task = Task { await subject.load() }
        try? await Task.sleep(for: .milliseconds(30))
        #expect(subject.isLoading())
        task.cancel()
        await task.value
        #expect(subject.isLoading(), "leaving a screen mid-load is not an error")
    }
}
