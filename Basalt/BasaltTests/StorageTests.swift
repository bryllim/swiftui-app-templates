import Foundation
import Testing
@testable import Basalt

struct StorageTests {
    private let url = Stage.temporaryFile()

    private func repository(_ first: Garden = Stage.garden()) -> FileGardenRepository { FileGardenRepository(url: url) { first } }

    private func write(_ text: String) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    @Test func whatIsWrittenIsReadBack() async throws {
        var garden = Stage.garden([Stage.session(note: "Chapter 3")])
        garden.running = Running(kind: .focus(Stage.thesis.id), planned: 1_500, startedAt: Stage.now + 0.125)
        garden.running?.pause(at: Stage.now + 60)
        garden.settings.ending = .sound
        let kept = garden
        try await repository().update { $0 = kept }
        #expect(try await repository(Garden()).garden() == kept)
    }

    @Test func theFirstGardenIsSeededOnce() async throws {
        _ = try await repository().garden()
        #expect(try await repository(Garden()).garden().projects.count == 2)
    }

    /// Notes, archiving, endings and notifications came later than the first gardens.
    @Test func aGardenFromBeforeStillOpens() async throws {
        let project = UUID().uuidString, session = UUID().uuidString
        try write("""
        {"version": 1, "chosen": "\(project)",
         "projects": [{"id": "\(project)", "name": "Thesis", "dailyAim": 60, "stone": "a shape from later"}],
         "sessions": [{"id": "\(session)", "projectID": "\(project)", "startedAt": 0, "endedAt": 1500, "focused": 1500, "planned": 1500}],
         "settings": {"focusMinutes": 30, "restMinutes": 5, "longRestMinutes": 15, "longRestEvery": 4, "dailyAim": 180, "appearance": "dark"}}
        """)
        let garden = try await repository().garden()
        #expect(garden.projects.first?.stone == .egg && garden.projects.first?.isArchived == false)
        #expect(garden.sessions.first?.note == "")
        #expect(garden.settings.focusMinutes == 30 && garden.settings.ending == .both && !garden.settings.notifies)
    }

    @Test(arguments: [("{ not a garden", .unreadable), (#"{"version": 99, "projects": [], "sessions": [], "settings": {}}"#, .fromNewerVersion)]
        as [(String, RepositoryError)])
    func aFileThatCannotBeReadIsNeverOverwritten(text: String, error: RepositoryError) async throws {
        try write(text)
        let repository = repository()
        await #expect(throws: error) { try await repository.garden() }
        await #expect(throws: error) { try await repository.update { $0 = Garden() } }
        #expect(try String(contentsOf: url, encoding: .utf8) == text)
    }

    @Test func aFailedWriteChangesNothing() async throws {
        let repository = repository()
        let before = try await repository.garden()
        // A folder where the file should go cannot be written over.
        try FileManager.default.removeItem(at: url)
        try FileManager.default.createDirectory(at: url.appending(path: "in the way"), withIntermediateDirectories: true)
        await #expect(throws: RepositoryError.unwritable) { try await repository.update { $0.projects = [] } }
        #expect(try await repository.garden() == before)
    }

    @Test func everyChangeIsAnnounced() async throws {
        let repository = repository()
        var changes = await repository.changes().makeAsyncIterator()
        try await repository.update { $0.settings.dailyAim = 60 }
        #expect(await changes.next() != nil)
    }

    @Test func aChangedSessionIsPutBackInPlaceAndADeletedOneReturns() {
        let first = Stage.session(hour: 8), second = Stage.session(hour: 9)
        var garden = Stage.garden([first.corrected(minutes: 5), second])
        garden.restore(first)
        #expect(garden.sessions == [first, second])
        garden.sessions = [second]
        garden.restore(first)
        #expect(Set(garden.sessions) == [first, second])
    }

    @Test func aNewProjectGetsAStoneNobodyHas() {
        #expect(Garden().nextStone == .egg)
        let next = Stage.garden().nextStone
        #expect(next != .egg && next != .wedge)
    }
}
