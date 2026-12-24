import Foundation
import Testing
@testable import Basalt

@MainActor
struct ViewModelTests {
    private func notices(_ repository: MockGardenRepository) -> NoticeViewModel { NoticeViewModel(repository: repository) }

    // MARK: Every screen, in every state

    @Test func everyScreenIsEmptyWithoutAnything() async {
        let app = AppEnvironment(repository: MockGardenRepository(Garden()), time: Stage.time)
        await app.garden.load()
        await app.patterns.load()
        await app.projects.load()
        await app.settings.load()
        #expect(app.garden.state.isEmpty && app.patterns.state.isEmpty && app.projects.state.isEmpty)
        #expect(app.settings.state.value != nil, "settings always have a value")
    }

    @Test func everyScreenFailsAndRecovers() async {
        func app() -> AppEnvironment {
            AppEnvironment(repository: MockGardenRepository(Stage.garden(), behaviour: .failingReads(1)), time: Stage.time)
        }
        let garden = app().garden, patterns = app().patterns, projects = app().projects, settings = app().settings
        let session = app().session(Stage.session().id), form = app().projectForm(.edit(Stage.thesis.id))
        await garden.load(); await patterns.load(); await projects.load(); await settings.load(); await session.load(); await form.load()
        #expect(garden.state.failure != nil && patterns.state.failure != nil && projects.state.failure != nil)
        #expect(settings.state.failure != nil && session.state.failure != nil && form.state.failure != nil)
        await garden.retry(); await patterns.retry(); await projects.retry(); await settings.retry(); await form.retry()
        #expect(garden.state.value != nil && patterns.state.value != nil && projects.state.value != nil)
        #expect(settings.state.value != nil && form.state.value != nil)
    }

    // MARK: Garden and sessions

    @Test func theGardenNarrowsToAProjectAndSaysWhenItHasNothing() async {
        let model = GardenViewModel(repository: MockGardenRepository(Stage.garden()), time: Stage.time)
        await model.load()
        #expect(model.state.value?.strip.count == 1)
        await model.show(only: Stage.admin.id)
        #expect(model.state.isEmpty)
        #expect(model.onlyProject?.name == "Admin")
        await model.show(only: UUID())
        #expect(model.only == nil, "a project that is gone cannot be a filter")
        #expect(model.state.value != nil)
    }

    @Test func correctingASessionCanBeUndone() async throws {
        let session = Stage.session(), repository = MockGardenRepository(Stage.garden([session])), notices = notices(repository)
        let model = SessionViewModel(session.id, repository: repository, time: Stage.time, notices: notices)
        await model.load()
        #expect(!model.isChanged)
        model.minutes = 15
        model.projectID = Stage.admin.id
        model.note = "  Shorter than I thought \n"
        #expect(model.isChanged)
        #expect(await model.save())
        let changed = try #require(try await repository.garden().sessions.first)
        #expect(changed.minutes == 15 && changed.projectID == Stage.admin.id && changed.note == "Shorter than I thought")
        await notices.undo()
        #expect(try await repository.garden().sessions == [session])
        #expect(notices.current == nil)
    }

    @Test func theTimesFollowTheLengthBeforeItIsSaved() async {
        let session = Stage.session(), repository = MockGardenRepository(Stage.garden([session]))
        let model = SessionViewModel(session.id, repository: repository, time: Stage.time, notices: notices(repository))
        await model.load()
        #expect(model.draft == session)
        model.minutes = 40
        #expect(model.draft?.startedAt == session.startedAt && model.draft?.endedAt == session.startedAt + 2_400)
        model.minutes = 10
        #expect(model.draft?.endedAt == session.startedAt + 600 && model.draft?.isFull == false)
    }

    @Test func deletingASessionCanBeUndone() async throws {
        let session = Stage.session(), repository = MockGardenRepository(Stage.garden([session])), notices = notices(repository)
        let model = SessionViewModel(session.id, repository: repository, time: Stage.time, notices: notices)
        await model.load()
        #expect(await model.delete())
        #expect(try await repository.garden().sessions.isEmpty)
        await notices.undo()
        #expect(try await repository.garden().sessions == [session])
    }

    @Test func aFailedSaveKeepsTheSheetOpenAndSaysSo() async {
        let session = Stage.session(), repository = MockGardenRepository(Stage.garden([session]), behaviour: .failingWrites)
        let notices = notices(repository), model = SessionViewModel(session.id, repository: repository, time: Stage.time, notices: notices)
        await model.load()
        model.minutes = 10
        #expect(await !model.save())
        #expect(await !model.delete())
        #expect(model.minutes == 10, "what was typed is still there")
        #expect(notices.current?.before == nil)
    }

    @Test func aSessionThatIsGoneIsSaidToBe() async {
        let repository = MockGardenRepository(Stage.garden())
        let model = SessionViewModel(UUID(), repository: repository, time: Stage.time, notices: notices(repository))
        await model.load()
        #expect(model.state.isEmpty)
    }

    @Test func anUndoThatFailsIsOfferedAgainAndAnOldTimerLeavesANewNotice() async {
        let repository = MockGardenRepository(Stage.garden(), behaviour: .failingWrites), notices = notices(repository)
        notices.offerUndo("Session deleted", to: .session(Stage.session()))
        let first = notices.current?.id
        await notices.undo()
        #expect(notices.current?.before != nil && notices.current?.id != first)
        if let first { notices.dismiss(first) }
        #expect(notices.current != nil)
    }

    // MARK: Projects

    @Test func aProjectNeedsANameAndIsThenChosen() async throws {
        let repository = MockGardenRepository(Stage.garden())
        let form = ProjectFormViewModel(.create, repository: repository, notices: notices(repository))
        await form.load()
        form.name = "  "
        #expect(await !form.save())
        #expect(form.needsName)
        form.name = " Spanish "
        #expect(!form.needsName)
        form.dailyAim = 20
        #expect(await form.save())
        let garden = try await repository.garden()
        #expect(garden.chosenProject?.name == "Spanish" && garden.chosenProject?.dailyAim == 20)
    }

    @Test func editingKeepsTheSessions() async throws {
        let repository = MockGardenRepository(Stage.garden())
        let form = ProjectFormViewModel(.edit(Stage.thesis.id), repository: repository, notices: notices(repository))
        await form.load()
        #expect(form.name == "Thesis" && form.stone == .egg)
        form.stone = .long
        #expect(await form.save())
        let garden = try await repository.garden()
        #expect(garden.project(Stage.thesis.id)?.stone == .long)
        #expect(garden.sessions.first?.projectID == Stage.thesis.id)
    }

    @Test func archivingLeavesTheStonesAndCanBeUndoneOrReversed() async throws {
        let repository = MockGardenRepository(Stage.garden()), notices = notices(repository)
        let form = ProjectFormViewModel(.edit(Stage.thesis.id), repository: repository, notices: notices)
        await form.load()
        #expect(await form.archive())
        var garden = try await repository.garden()
        #expect(garden.openProjects.map(\.name) == ["Admin"])
        #expect(garden.chosenProject?.name == "Admin", "the next session cannot be for something put away")
        #expect(garden.sessions.count == 1)
        await notices.undo()
        #expect(try await repository.garden().chosenProject?.name == "Thesis")

        await form.load()
        _ = await form.archive()
        let list = ProjectsViewModel(repository: repository, time: Stage.time, notices: notices)
        await list.load()
        #expect(list.state.value?.archived.map(\.name) == ["Thesis"])
        await list.bringBack(Stage.thesis)
        garden = try await repository.garden()
        #expect(garden.openProjects.count == 2)
    }

    // MARK: Patterns

    @Test func patternsReadTheLastFourWeeks() async {
        let sessions = [Stage.session(hour: 9), Stage.session(daysAgo: 1, hour: 9, minutes: 10), Stage.session(daysAgo: 28, hour: 20)]
        let model = PatternsViewModel(repository: MockGardenRepository(Stage.garden(sessions)), time: Stage.time)
        await model.load()
        #expect(model.state.value?.sessions == 2 && model.state.value?.fullSessions == 1)
        #expect(model.state.value?.hours.minutes[20] == 0)
        model.step(1)
        #expect(model.hour == 10)
        (0..<30).forEach { _ in model.step(-1) }
        #expect(model.hour == 7, "it stops at the first hour shown")
    }

    // MARK: Settings

    @Test func aSettingIsSavedAndAFailedOneGoesBack() async throws {
        let repository = MockGardenRepository(Stage.garden())
        let model = SettingsViewModel(repository: repository, notices: notices(repository), reminder: SilentReminder())
        await model.load()
        await model.set(\.focusMinutes, to: 50)
        #expect(try await repository.garden().settings.focusMinutes == 50)

        let stuck = MockGardenRepository(Stage.garden(), behaviour: .failingWrites), said = notices(stuck)
        let failing = SettingsViewModel(repository: stuck, notices: said, reminder: SilentReminder())
        await failing.load()
        await failing.set(\.focusMinutes, to: 50)
        #expect(failing.state.value?.focusMinutes == 25)
        #expect(said.current != nil)
    }

    @Test func onlyTurningNotificationsOnAsksForThem() async throws {
        let repository = MockGardenRepository(Stage.garden()), refusing = ReminderSpy(isAllowed: false)
        let model = SettingsViewModel(repository: repository, notices: notices(repository), reminder: refusing)
        await model.load()
        #expect(await refusing.asked == 0)
        await model.setNotifies(true)
        #expect(model.isRefused)
        #expect(try await repository.garden().settings.notifies == false)

        let willing = ReminderSpy()
        let allowed = SettingsViewModel(repository: repository, notices: notices(repository), reminder: willing)
        await allowed.load()
        await allowed.setNotifies(true)
        #expect(try await repository.garden().settings.notifies)
        await allowed.setNotifies(false)
        #expect(await willing.asked == 1)
        #expect(await willing.waiting == nil)
    }

    @Test func aChangeOnOneScreenReachesAnother() async throws {
        let repository = MockGardenRepository(Stage.garden([]))
        let app = AppEnvironment(repository: repository, time: Stage.time)
        let watching = [Task { await app.garden.observe() }, Task { await app.appearance.observe() }]
        defer { watching.forEach { $0.cancel() } }
        #expect(await eventually { app.garden.state.isEmpty })
        try await repository.update { garden in
            garden.sessions = [Stage.session()]
            garden.settings.appearance = .dark
        }
        #expect(await eventually { app.garden.state.value != nil && app.appearance.choice == .dark })
    }
}
