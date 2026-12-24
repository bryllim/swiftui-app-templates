import SwiftUI
import Testing
@testable import Lumen

/// The way out when the journal is damaged: a new one, with the old file kept.
struct StartingOverTests {
    private let url = Stage.temporaryFile()
    private let damage = Data("{ \"version\": 1, \"habits\": [ { \"na".utf8)

    private var folder: URL { url.deletingLastPathComponent() }

    private func put(_ data: Data) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: url)
    }

    private func names() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    private func repository() -> FileHabitRepository {
        FileHabitRepository(url: url) { SampleJournal.make(today: Stage.today) }
    }

    /// Shut, nothing can be added to, taken from or renamed in the folder.
    private func setFolder(open: Bool) throws {
        try FileManager.default.setAttributes([.posixPermissions: open ? 0o755 : 0o555], ofItemAtPath: folder.path)
    }

    @Test func theDamagedFileIsKeptAndTheNewJournalIsEmptyAndWorks() async throws {
        try put(damage)
        let repository = repository()
        await #expect(throws: RepositoryError.unreadable) { try await repository.journal() }
        try await repository.startOver()
        #expect(try await repository.journal() == Journal(), "the samples must not come back")

        let kept = try #require(try names().first { $0 != "journal.json" })
        #expect(kept.hasPrefix("journal-unreadable-") && kept.hasSuffix(".json"))
        #expect(try Data(contentsOf: folder.appending(path: kept)) == damage)

        let habit = Stage.habit()
        try await repository.add(habit)
        #expect(try await self.repository().journal().habits == [habit])
        #expect(try names().count == 2)
    }

    @Test func aJournalThatOpensIsRefused() async throws {
        let habit = Stage.habit()
        _ = try await FileHabitRepository(url: url) { Journal(habits: [habit]) }.journal()
        let before = try Data(contentsOf: url)
        // Once without having read it, and once after.
        let repository = repository()
        await #expect(throws: RepositoryError.stillReadable) { try await repository.startOver() }
        await #expect(throws: RepositoryError.stillReadable) { try await repository.startOver() }
        #expect(try await repository.journal().habits == [habit])
        #expect(try Data(contentsOf: url) == before)
        #expect(try names() == ["journal.json"])
    }

    @Test func aFileFromANewerVersionIsRefusedEvenIfItsShapeIsUnknown() async throws {
        let newer = Data("{ \"version\": \(Journal.currentVersion + 1), \"rooms\": [] }".utf8)
        try put(newer)
        let repository = repository()
        await #expect(throws: RepositoryError.fromNewerVersion) { try await repository.journal() }
        await #expect(throws: RepositoryError.fromNewerVersion) { try await repository.startOver() }
        #expect(try Data(contentsOf: url) == newer)
        #expect(try names() == ["journal.json"])
    }

    @Test func aFileThePhoneWillNotHandOverIsRefused() async throws {
        try put(damage)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        let repository = repository()
        await #expect(throws: RepositoryError.unavailable) { try await repository.journal() }
        await #expect(throws: RepositoryError.unavailable) { try await repository.startOver() }
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
        #expect(try Data(contentsOf: url) == damage)
        #expect(try names() == ["journal.json"])
    }

    @Test func ifTheFileCannotBeMovedNothingChanges() async throws {
        try put(damage)
        let repository = repository()
        try setFolder(open: false)
        await #expect(throws: RepositoryError.unwritable) { try await repository.startOver() }
        try setFolder(open: true)
        #expect(try Data(contentsOf: url) == damage)
        #expect(try names() == ["journal.json"])
        await #expect(throws: RepositoryError.unreadable) { try await repository.journal() }
        try await repository.startOver()
        #expect(try await repository.journal().habits.isEmpty)
    }

    @Test func ifTheNewJournalCannotBeWrittenTheOldFileGoesBack() throws {
        try put(damage)
        #expect(throws: RepositoryError.unwritable) {
            try FileManager.default.setAside(url) { throw RepositoryError.unwritable }
        }
        #expect(try Data(contentsOf: url) == damage)
        #expect(try names() == ["journal.json"])
    }

    @Test @MainActor func todayGoesFromFailedToEmpty() async throws {
        try put(damage)
        let model = HomeViewModel(repository: repository(), time: Stage.time)
        await model.load()
        #expect(model.state.failure?.canStartOver == true)
        await model.retry()
        #expect(model.state.failure?.canStartOver == true)
        try setFolder(open: false)
        #expect(await model.startOver() == false)
        #expect(model.state.failure?.canStartOver == true)
        try setFolder(open: true)
        #expect(await model.startOver())
        #expect(model.state.isEmpty)
    }

    @Test @MainActor func aJournalThatOpensAfterAllIsShown() async throws {
        try put(damage)
        let model = HomeViewModel(repository: repository(), time: Stage.time)
        await model.load()
        _ = try FileManager.default.removeItem(at: url)
        _ = try await repository().journal()
        #expect(await model.startOver())
        #expect(model.state.value?.all.count == 8)
        #expect(try names() == ["journal.json"])
    }

    @Test func onlyADamagedJournalOffersIt() {
        for error in [RepositoryError.unavailable, .fromNewerVersion, .unwritable, .habitMissing, .stillReadable] {
            #expect(!LoadFailure(error).canStartOver)
        }
        #expect(!LoadFailure(CocoaError(.fileReadUnknown)).canStartOver)
        #expect(LoadFailure(RepositoryError.unreadable).canStartOver)
    }

    @Test @MainActor func theScreenAsksOnceAndThenOpensEmpty() async throws {
        try put(damage)
        let app = AppEnvironment(repository: repository(), time: Stage.time)
        let screen = try Hosted(RootView(app: app))
        defer { screen.close() }
        #expect(await eventually { screen.button("Try again") != nil })
        let offer = try #require(screen.button("Start a new journal"), "\(screen.labels)")
        #expect(offer.frame.height >= 44)
        try await screen.press("Start a new journal")
        #expect(await eventually { screen.button("Not now") != nil })
        #expect(try names() == ["journal.json"], "asking must not move anything")
        try await screen.press("Start a new journal")
        #expect(await eventually { app.router.sheet == nil && screen.button("Add a habit") != nil }, "\(screen.labels)")
        #expect(try names().count == 2)
    }

    @Test @MainActor func bothWaysOnCanBeReachedInTheLargestText() async throws {
        try put(damage)
        let app = AppEnvironment(repository: repository(), time: Stage.time)
        let screen = try Hosted(RootView(app: app).environment(\.dynamicTypeSize, .accessibility5))
        defer { screen.close() }
        #expect(await eventually { screen.button("Start a new journal") != nil })
        let lowest = try #require(screen.button("Start a new journal")).frame.maxY
        let bar = try #require(screen.button("Today")).frame.minY
        #expect(lowest <= bar || !screen.scrollHeights.isEmpty, "it ends at \(lowest), under the bar at \(bar)")
    }
}
