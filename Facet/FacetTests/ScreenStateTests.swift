@testable import Facet
import Foundation
import Testing

/// Every screen's and sheet's view model through loading, empty, loaded, failed and retry.
@MainActor
struct ScreenStateTests {
    enum Screen: String, CaseIterable, Sendable { case home, decks, deck, progress, study, settings, cardForm, deckForm, paste }

    private struct Subject {
        var load: () async -> Void
        var retry: () async -> Void
        var kind: () -> LoadStateKind
    }

    enum LoadStateKind { case loading, empty, loaded, failed }

    private func subject(_ screen: Screen, _ repository: MockLibraryRepository, deck: Deck.ID = Bench.spanish) -> Subject {
        func wrap<Value>(_ state: @escaping () -> LoadState<Value>, _ load: @escaping () async -> Void, _ retry: @escaping () async -> Void) -> Subject {
            Subject(load: load, retry: retry) {
                switch state().kind { case .loading: .loading; case .empty: .empty; case .loaded: .loaded; case .failed: .failed }
            }
        }
        let time = Bench.time, stone = SampleLibrary.stone(0)
        switch screen {
        case .home:
            let model = HomeViewModel(repository: repository, time: time)
            return wrap({ model.state }, model.load, model.retry)
        case .decks:
            let model = DecksViewModel(repository: repository, time: time)
            return wrap({ model.state }, model.load, model.retry)
        case .deck:
            let model = DeckViewModel(deck: deck, stone: stone, repository: repository, time: time)
            return wrap({ model.state }, model.load, model.retry)
        case .progress:
            let model = ProgressViewModel(repository: repository, time: time)
            return wrap({ model.state }, model.load, model.retry)
        case .study:
            let model = StudyViewModel(deck: deck, stone: stone, repository: repository, time: time, speaker: SilentSpeaker())
            return wrap({ model.state }, model.load, model.retry)
        case .settings:
            let model = SettingsViewModel(repository: repository)
            return wrap({ model.state }, model.load, model.retry)
        case .cardForm:
            let model = CardFormViewModel(deck: deck, card: SampleLibrary.cardID(0, 0), repository: repository, time: time)
            return wrap({ model.state }, model.load, model.retry)
        case .deckForm:
            let model = DeckFormViewModel(deck: deck, repository: repository, seed: 1)
            return wrap({ model.state }, model.load, model.retry)
        case .paste:
            let model = ImportViewModel(deck: deck, repository: repository)
            return wrap({ model.state }, model.load, model.retry)
        }
    }

    @Test(arguments: Screen.allCases)
    func loadsWhatIsThere(screen: Screen) async {
        let subject = subject(screen, Bench.repository())
        #expect(subject.kind() == .loading)
        await subject.load()
        #expect(subject.kind() == .loaded)
    }

    /// An empty library for the sections, a deck with nothing in it for its page and a session, and a deck that has
    /// been deleted for the sheets.
    @Test(arguments: Screen.allCases)
    func saysWhenThereIsNothing(screen: Screen) async {
        let bare = Bench.deck([])
        let isInDeck = screen == .deck || screen == .study
        let subject = subject(screen, Bench.repository(Library(decks: isInDeck ? [bare] : [])), deck: bare.id)
        await subject.load()
        // Settings always have something to show.
        #expect(subject.kind() == (screen == .settings ? .loaded : .empty))
    }

    @Test(arguments: Screen.allCases)
    func failsThenRecoversOnRetry(screen: Screen) async {
        let subject = subject(screen, Bench.repository(Bench.samples, .failingReads(2)))
        await subject.load()
        #expect(subject.kind() == .failed)
        await subject.retry()
        #expect(subject.kind() == .failed)
        await subject.retry()
        #expect(subject.kind() == .loaded)
    }

    @Test(arguments: Screen.allCases)
    func leavingWhileItLoadsIsNotAnError(screen: Screen) async {
        let subject = subject(screen, Bench.repository(Bench.samples, .stalled))
        let task = Task { await subject.load() }
        try? await Task.sleep(for: .milliseconds(30))
        #expect(subject.kind() == .loading)
        task.cancel()
        await task.value
        #expect(subject.kind() == .loading)
    }

    @Test func screensFollowTheLibrary() async throws {
        let repository = Bench.repository(), model = DecksViewModel(repository: repository, time: Bench.time)
        let watching = Task { await model.observe() }
        defer { watching.cancel() }
        #expect(await eventually { model.state.value?.count == 5 })
        try await repository.update { _ = try $0.removeDeck(Bench.spanish) }
        #expect(await eventually { model.state.value?.count == 4 })
    }
}
