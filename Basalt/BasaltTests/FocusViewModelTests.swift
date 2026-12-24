import Foundation
import Testing
@testable import Basalt

/// A clock that only moves when it is told to.
private final class HandClock: TimeSource, @unchecked Sendable {
    private let lock = NSLock()
    private var moment: Date
    let timeZone = Stage.zone

    init(_ moment: Date) { self.moment = moment }

    var now: Date { lock.withLock { moment } }
    func move(by seconds: TimeInterval) { lock.withLock { moment += seconds } }
}

@MainActor
struct FocusViewModelTests {
    private let clock = HandClock(Stage.now)

    private func open(_ repository: MockGardenRepository, reminder: any Reminder = SilentReminder()) async -> (FocusViewModel, NoticeViewModel) {
        let notices = NoticeViewModel(repository: repository)
        let model = FocusViewModel(repository: repository, time: clock, notices: notices, reminder: reminder)
        await model.load()
        return (model, notices)
    }

    @Test func aWholeSessionIsKeptWithItsPause() async throws {
        let repository = MockGardenRepository(Stage.garden([]))
        let (model, _) = await open(repository)
        await model.start()
        #expect(model.phase == .working)
        clock.move(by: 600)
        await model.togglePause()
        #expect(model.phase == .paused)
        clock.move(by: 3_600)
        await model.settle()
        #expect(model.phase == .paused, "a pause never runs out")
        await model.togglePause()
        clock.move(by: 899)
        await model.settle()
        #expect(model.phase == .working)
        clock.move(by: 1)
        await model.settle()
        #expect(model.phase == .finished)
        let kept = try #require(try await repository.garden().sessions.first)
        #expect(kept.minutes == 25 && kept.isFull)
        #expect(kept.endedAt == Stage.now + 5_100)
    }

    @Test func oneOverBeforeTheAppCameBackIsRecordedOnceAndInSilence() async throws {
        var garden = Stage.garden([])
        garden.running = Running(kind: .focus(Stage.thesis.id), planned: 1_500, startedAt: Stage.now - 7_200)
        let repository = MockGardenRepository(garden)
        let (model, _) = await open(repository)
        #expect(model.phase == .finished)
        #expect(model.finish?.session.endedAt == Stage.now - 5_700)
        #expect(model.endings == 0, "a sound two hours late helps nobody")
        await model.settle()
        let stored = try await repository.garden()
        #expect(stored.sessions.count == 1)
        #expect(stored.running == nil)
    }

    @Test func theEndIsHeardWhenSomeoneIsThere() async {
        let (model, _) = await open(MockGardenRepository(Stage.garden([])))
        await model.start()
        clock.move(by: 1_500)
        await model.settle()
        #expect(model.endings == 1)
    }

    @Test func endingEarlyKeepsWhatWasGivenUnlessItLeftNoRing() async throws {
        let repository = MockGardenRepository(Stage.garden([]))
        let (model, _) = await open(repository)
        await model.start()
        clock.move(by: 40)
        await model.end()
        #expect(model.phase == .setting)
        #expect(try await repository.garden().sessions.isEmpty)
        await model.start()
        clock.move(by: 14 * 60)
        await model.end()
        #expect(model.phase == .finished)
        #expect(model.finish?.session.isFull == false)
        #expect(model.finish?.isLongRestNext == false)
    }

    @Test func theFourthSessionEarnsTheLongBreak() async throws {
        let repository = MockGardenRepository(Stage.garden((8..<11).map { Stage.session(hour: $0) }))
        let (model, _) = await open(repository)
        await model.start()
        clock.move(by: 1_500)
        await model.settle()
        #expect(model.finish?.isLongRestNext == true)
        await model.startRest()
        #expect(model.phase == .resting)
        #expect(model.running?.planned == 900)
        clock.move(by: 900)
        await model.settle()
        #expect(model.phase == .setting)
        #expect(try await repository.garden().sessions.count == 4, "a break is not a session")
    }

    @Test func aStartThatCannotBeSavedIsTakenBack() async {
        let (model, notices) = await open(MockGardenRepository(Stage.garden(), behaviour: .failingWrites))
        await model.start()
        #expect(model.phase == .setting)
        #expect(notices.current != nil)
    }

    @Test func theFirstProjectFillsAnEmptyGarden() async {
        let (model, _) = await open(MockGardenRepository(Garden()))
        #expect(model.state.isEmpty)
        await model.addProject(named: "   ")
        await model.load()
        #expect(model.state.isEmpty)
        await model.addProject(named: "  Thesis ")
        await model.load()
        #expect(model.project?.name == "Thesis")
    }

    @Test func aFailedReadRecovers() async {
        let (model, _) = await open(MockGardenRepository(Stage.garden(), behaviour: .failingReads(1)))
        #expect(model.state.failure != nil)
        await model.retry()
        #expect(model.state.value?.minutesToday == 25)
    }

    @Test func aNoteWrittenAtTheEndShowsAtOnce() async throws {
        let repository = MockGardenRepository(Stage.garden([]))
        let (model, _) = await open(repository)
        await model.start()
        clock.move(by: 1_500)
        await model.settle()
        let id = try #require(model.finish?.session.id)
        try await repository.update { garden in garden.sessions.indices.filter { garden.sessions[$0].id == id }.forEach { garden.sessions[$0].note = "Done" } }
        await model.load()
        #expect(model.finish?.session.note == "Done")
    }

    @Test func theDialFollowsSettingsUntilItIsTouched() async throws {
        let repository = MockGardenRepository(Stage.garden())
        let (model, _) = await open(repository)
        try await repository.update { $0.settings.focusMinutes = 45 }
        await model.load()
        #expect(model.dial.minutes == 45)
        model.setMinutes(30)
        await model.load()
        #expect(model.dial.minutes == 30)
    }

    // MARK: Notifications

    @Test func nothingIsScheduledUnlessItWasAskedFor() async {
        let spy = ReminderSpy()
        let (model, _) = await open(MockGardenRepository(Stage.garden()), reminder: spy)
        await model.start()
        #expect(await spy.waiting == nil)
        #expect(await spy.asked == 0)
    }

    @Test func aReminderFollowsPausesAndGoesWhenItIsOver() async {
        var garden = Stage.garden()
        garden.settings.notifies = true
        let spy = ReminderSpy()
        let (model, _) = await open(MockGardenRepository(garden), reminder: spy)
        await model.start()
        #expect(await spy.waiting?.moment == Stage.now + 1_500)
        clock.move(by: 60)
        await model.togglePause()
        #expect(await spy.waiting == nil)
        clock.move(by: 600)
        await model.togglePause()
        #expect(await spy.waiting?.moment == Stage.now + 2_100)
        await model.end()
        #expect(await spy.waiting == nil)
    }

    @Test func turnedOnHalfwayItCoversTheSessionThatIsRunning() async throws {
        let repository = MockGardenRepository(Stage.garden()), spy = ReminderSpy()
        let (model, _) = await open(repository, reminder: spy)
        await model.start()
        try await repository.update { $0.settings.notifies = true }
        await model.load()
        #expect(await spy.waiting?.moment == Stage.now + 1_500)
    }
}
