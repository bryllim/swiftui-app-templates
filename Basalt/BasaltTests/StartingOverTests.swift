import SwiftUI
import Testing
@testable import Basalt

/// The way out when the garden is damaged: an empty one, with the old file kept.
struct StartingOverTests {
    private let url = Stage.temporaryFile()
    private let damage = Data("{ \"version\": 1, \"projects\": [ { \"na".utf8)

    private var folder: URL { url.deletingLastPathComponent() }

    private func put(_ data: Data) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: url)
    }

    private func names() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() }

    private func repository() -> FileGardenRepository {
        FileGardenRepository(url: url) { SampleGarden.make(now: Stage.now, timeZone: Stage.zone) }
    }

    /// Shut, nothing can be added to, taken from or renamed in the folder.
    private func setFolder(open: Bool) throws {
        try FileManager.default.setAttributes([.posixPermissions: open ? 0o755 : 0o555], ofItemAtPath: folder.path)
    }

    // MARK: The file

    @Test func theDamagedFileIsKeptByteForByteAndTheNewGardenWorks() async throws {
        try put(damage)
        let repository = repository()
        await #expect(throws: RepositoryError.unreadable) { try await repository.garden() }
        try await repository.startOver()
        #expect(try await repository.garden() == Garden(), "the samples must not come back")

        let kept = try #require(try names().first { $0 != "garden.json" })
        #expect(kept.hasPrefix("garden-unreadable-") && kept.hasSuffix(".json"))
        #expect(try Data(contentsOf: folder.appending(path: kept)) == damage)

        try await repository.update { $0.projects = [Stage.thesis] }
        #expect(try await self.repository().garden().projects == [Stage.thesis])
        #expect(try names().count == 2)
    }

    @Test func aGardenThatOpensIsRefused() async throws {
        try await repository().update { $0 = Stage.garden() }
        let before = try Data(contentsOf: url)
        // Once without having read it, and once after.
        let repository = repository()
        await #expect(throws: RepositoryError.stillReadable) { try await repository.startOver() }
        await #expect(throws: RepositoryError.stillReadable) { try await repository.startOver() }
        #expect(try await repository.garden().projects == Stage.garden().projects)
        #expect(try Data(contentsOf: url) == before)
        #expect(try names() == ["garden.json"])
    }

    @Test func aFileFromANewerVersionIsRefusedEvenIfItsShapeIsUnknown() async throws {
        let newer = Data("{ \"version\": \(Garden.currentVersion + 1), \"ponds\": [] }".utf8)
        try put(newer)
        let repository = repository()
        await #expect(throws: RepositoryError.fromNewerVersion) { try await repository.garden() }
        await #expect(throws: RepositoryError.fromNewerVersion) { try await repository.startOver() }
        #expect(try Data(contentsOf: url) == newer)
        #expect(try names() == ["garden.json"])
    }

    @Test func aFileThePhoneWillNotHandOverIsRefused() async throws {
        try put(damage)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        let repository = repository()
        await #expect(throws: RepositoryError.unavailable) { try await repository.garden() }
        await #expect(throws: RepositoryError.unavailable) { try await repository.startOver() }
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
        #expect(try Data(contentsOf: url) == damage)
        #expect(try names() == ["garden.json"])
    }

    @Test func ifTheFileCannotBeMovedNothingChanges() async throws {
        try put(damage)
        let repository = repository()
        try setFolder(open: false)
        await #expect(throws: RepositoryError.unwritable) { try await repository.startOver() }
        try setFolder(open: true)
        #expect(try Data(contentsOf: url) == damage)
        #expect(try names() == ["garden.json"])
        await #expect(throws: RepositoryError.unreadable) { try await repository.garden() }
    }

    @Test func ifTheNewGardenCannotBeWrittenTheOldFileGoesBack() throws {
        try put(damage)
        #expect(throws: RepositoryError.unwritable) {
            try FileManager.default.setAside(url) { throw RepositoryError.unwritable }
        }
        #expect(try Data(contentsOf: url) == damage)
        #expect(try names() == ["garden.json"])
    }

    // MARK: The app

    @Test func onlyADamagedGardenOffersIt() {
        for error in [RepositoryError.unavailable, .fromNewerVersion, .unwritable, .stillReadable] { #expect(!LoadFailure(error).canStartOver) }
        #expect(!LoadFailure(CocoaError(.fileReadUnknown)).canStartOver)
        #expect(LoadFailure(RepositoryError.unreadable).canStartOver)
    }

    @Test @MainActor func aFailedMoveIsSaidAndTheErrorStays() async throws {
        try put(damage)
        let app = AppEnvironment(repository: repository(), time: Stage.time)
        await app.focus.load()
        try setFolder(open: false)
        #expect(await app.focus.startOver() == false)
        try setFolder(open: true)
        #expect(app.focus.state.failure?.canStartOver == true)
        #expect(app.notices.current != nil)
        #expect(await app.focus.startOver())
        #expect(app.focus.state.isEmpty)
    }

    /// Its notification was asked for before the app was closed, and would name a session that is gone.
    @Test @MainActor func aSessionThatWasRunningEndsWithTheOldGarden() async throws {
        var garden = Stage.garden()
        garden.running = Running(kind: .focus(Stage.thesis.id), planned: 1_500, startedAt: Stage.now - 300)
        let repository = MockGardenRepository(garden), reminder = ReminderSpy()
        let model = FocusViewModel(repository: repository, time: Stage.time, notices: NoticeViewModel(repository: repository), reminder: reminder)
        await model.load()
        #expect(model.phase == .working)
        await reminder.say("Time is up", "", at: Stage.now + 1_200, withSound: true)
        await repository.damage()
        await model.load()
        #expect(model.state.failure?.canStartOver == true)
        #expect(await model.startOver())
        #expect(model.state.isEmpty && model.running == nil && model.finish == nil && model.phase == .setting)
        #expect(await reminder.waiting == nil)
    }

    /// If the file was only out of reach for a moment, the session in it goes on.
    @Test @MainActor func aGardenThatOpensAfterAllKeepsItsRunningSession() async throws {
        try put(damage)
        let reminder = ReminderSpy(), repository = repository()
        let model = FocusViewModel(repository: repository, time: Stage.time, notices: NoticeViewModel(repository: repository), reminder: reminder)
        await model.load()
        await reminder.say("Time is up", "", at: Stage.now + 1_200, withSound: true)
        try FileManager.default.removeItem(at: url)
        try await self.repository().update { garden in
            garden = Stage.garden()
            garden.running = Running(kind: .focus(Stage.thesis.id), planned: 1_500, startedAt: Stage.now - 300)
        }
        #expect(await model.startOver())
        #expect(model.phase == .working)
        #expect(await reminder.waiting != nil)
        #expect(try names() == ["garden.json"])
    }
}

/// The same from the screens, because the way out has to be found wherever the error is met.
@MainActor
@Suite(.serialized)
struct StartingOverScreenTests {
    @Test(arguments: Place.allCases)
    func everyPlaceAsksOnceAndThenOpensEmpty(place: Place) async throws {
        let url = Stage.temporaryFile(), folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{ not a garden".utf8).write(to: url)
        func count() throws -> Int { try FileManager.default.contentsOfDirectory(atPath: folder.path).count }

        let app = AppEnvironment(repository: FileGardenRepository(url: url) { Garden() }, time: Stage.time)
        app.router.place = place
        let screen = try Hosted(RootView(app: app))
        defer { screen.close() }
        #expect(await eventually { screen.button("Try again") != nil })
        let offer = try #require(screen.button("Start a new garden"), "\(screen.labels)")
        #expect(offer.frame.height >= 43.9)
        try await screen.press("Start a new garden")
        #expect(await eventually { screen.button("Not now") != nil }, "\(screen.labels)")
        #expect(try count() == 1, "asking must not move anything")
        try await screen.press("Start a new garden")
        #expect(await eventually { app.router.sheet == nil && screen.button("Try again") == nil }, "\(screen.labels)")
        let way = switch place {
        case .home: "Add a project"
        case .garden, .patterns: "Start a session"
        case .projects: "New project"
        case .settings: "Projects, 0"
        }
        #expect(await eventually { screen.labels.contains(way) }, "\(screen.labels)")
        #expect(try count() == 2)
    }

    @Test func aPassingErrorOffersOnlyToTryAgain() async throws {
        let app = AppEnvironment(repository: MockGardenRepository(Stage.garden(), behaviour: .failingReads(9)), time: Stage.time)
        let screen = try Hosted(RootView(app: app))
        defer { screen.close() }
        #expect(await eventually { screen.button("Try again") != nil })
        #expect(screen.button("Start a new garden") == nil)
    }
}
