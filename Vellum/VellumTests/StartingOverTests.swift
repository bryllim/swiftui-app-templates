import Foundation
import Testing
@testable import Vellum

@Suite("Starting over when the journal is damaged")
struct StartingOverTests {
    private let folder = scratchFolder()
    private let damage = Data("{\"version\":1,\"entries\":[{\"te".utf8)

    private var journal: URL { folder.appending(path: "journal.json") }
    private var drafts: URL { folder.appending(path: "drafts.json") }

    private func put(_ data: Data, at file: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: file)
    }

    private func names() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    /// What is in the one file kept under another name.
    private func kept(_ prefix: String) throws -> Data {
        let found = try names().filter { $0.hasPrefix("\(prefix)-unreadable-") && $0.hasSuffix(".json") }
        #expect(found.count == 1)
        return try Data(contentsOf: folder.appending(path: try #require(found.first)))
    }

    private func repository() -> FileJournalRepository {
        FileJournalRepository(directory: folder) { SeedJournal.entries(clock: noon) }
    }

    /// Shut, nothing can be added to, taken from or renamed in the folder.
    private func setFolder(open: Bool) throws {
        try FileManager.default.setAttributes([.posixPermissions: open ? 0o755 : 0o555], ofItemAtPath: folder.path)
    }

    @MainActor
    private func pages(_ repository: any JournalRepository) -> PagesViewModel {
        PagesViewModel(repository: repository, clock: noon, memory: ForgetfulPromptMemory())
    }

    // MARK: The journal

    @Test("The damaged file is kept byte for byte, and the new journal is empty and works")
    func startsOver() async throws {
        try put(damage, at: journal)
        let repository = repository()
        await #expect(throws: JournalFailure.unreadable) { try await repository.entries() }
        try await repository.startOver()
        #expect(try await repository.entries().isEmpty, "the sample pages must not come back")
        #expect(try kept("journal") == damage)

        let page = entry("A new start")
        try await repository.save(page)
        #expect(try await self.repository().entries() == [page])
        #expect(try names().count == 2)
    }

    @Test("A draft that can be read stays through it")
    func keepsDrafts() async throws {
        try put(damage, at: journal)
        let draft = Draft(text: "half a tho", mood: .clear)
        let repository = repository()
        try await repository.saveDraft(draft, for: .newPage)
        try await repository.startOver()
        #expect(try await repository.draft(for: .newPage) == draft)
        #expect(try await self.repository().draft(for: .newPage) == draft)
    }

    @Test("A journal that opens is refused")
    func refusesGood() async throws {
        let page = entry()
        try await FileJournalRepository(directory: folder).save(page)
        let before = try Data(contentsOf: journal)
        // Once without having read it, and once after.
        let repository = repository()
        await #expect(throws: JournalFailure.stillReadable) { try await repository.startOver() }
        #expect(try await repository.entries() == [page])
        await #expect(throws: JournalFailure.stillReadable) { try await repository.startOver() }
        #expect(try Data(contentsOf: journal) == before)
        #expect(try names() == ["journal.json"])
    }

    @Test("A file from a newer version is left alone", arguments: [
        "{\"version\":2,\"entries\":[]}", "{\"version\":2,\"volumes\":{}}"
    ])
    func refusesNewer(text: String) async throws {
        try put(Data(text.utf8), at: journal)
        try put(damage, at: drafts)
        let repository = repository()
        await #expect(throws: JournalFailure.fromNewerVersion) { try await repository.entries() }
        await #expect(throws: JournalFailure.fromNewerVersion) { try await repository.save(entry()) }
        await #expect(throws: JournalFailure.fromNewerVersion) { try await repository.startOver() }
        // Its drafts can't say which version they are from, so they go by the journal.
        await #expect(throws: JournalFailure.fromNewerVersion) { try await repository.saveDraft(Draft(text: "a"), for: .newPage) }
        #expect(try Data(contentsOf: journal) == Data(text.utf8))
        #expect(try Data(contentsOf: drafts) == damage)
        #expect(try names() == ["drafts.json", "journal.json"])
    }

    @Test("A file the phone won't hand over is refused")
    func refusesUnavailable() async throws {
        try put(damage, at: journal)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: journal.path)
        let repository = repository()
        await #expect(throws: JournalFailure.unavailable) { try await repository.entries() }
        await #expect(throws: JournalFailure.unavailable) { try await repository.startOver() }
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: journal.path)
        #expect(try Data(contentsOf: journal) == damage)
        #expect(try names() == ["journal.json"])
    }

    @Test("If the file can't be moved nothing changes")
    func failedMove() async throws {
        try put(damage, at: journal)
        let repository = repository()
        try setFolder(open: false)
        await #expect(throws: JournalFailure.unwritable) { try await repository.startOver() }
        try setFolder(open: true)
        #expect(try Data(contentsOf: journal) == damage)
        #expect(try names() == ["journal.json"])
        await #expect(throws: JournalFailure.unreadable) { try await repository.entries() }
        try await repository.startOver()
        #expect(try await repository.entries().isEmpty)
    }

    @Test("If the new journal can't be written the old file goes back")
    func failedWrite() throws {
        try put(damage, at: journal)
        #expect(throws: JournalFailure.unwritable) {
            try FileManager.default.setAside(journal) { throw JournalFailure.unwritable }
        }
        #expect(try Data(contentsOf: journal) == damage)
        #expect(try names() == ["journal.json"])
    }

    // MARK: Drafts

    @Test("Damaged drafts don't block the journal, and are kept when a new draft takes their place")
    @MainActor
    func damagedDrafts() async throws {
        let page = entry("Kept")
        try await FileJournalRepository(directory: folder).save(page)
        try put(damage, at: drafts)
        let repository = repository()
        let model = pages(repository)
        await model.load()
        #expect(model.state.value?.days.first?.entries == [page])
        #expect(try Data(contentsOf: drafts) == damage, "looking must not move anything")

        let draft = Draft(text: "A new one")
        try await repository.saveDraft(draft, for: .newPage)
        #expect(try kept("drafts") == damage)
        #expect(try await self.repository().draft(for: .newPage) == draft)
        #expect(try await self.repository().entries() == [page])

        try await repository.saveDraft(Draft(text: "And another"), for: .newPage)
        #expect(try kept("drafts") == damage)
    }

    @Test("If damaged drafts can't be moved they aren't written over")
    func draftsFailedMove() async throws {
        try await FileJournalRepository(directory: folder).save(entry())
        try put(damage, at: drafts)
        let repository = repository()
        try setFolder(open: false)
        await #expect(throws: JournalFailure.unwritable) { try await repository.saveDraft(Draft(text: "a"), for: .newPage) }
        try setFolder(open: true)
        #expect(try Data(contentsOf: drafts) == damage)
        #expect(try names() == ["drafts.json", "journal.json"])
    }

    @Test("Drafts the phone won't hand over don't block the journal, and can't be written over")
    @MainActor
    func unavailableDrafts() async throws {
        let page = entry("Kept")
        let first = FileJournalRepository(directory: folder)
        try await first.save(page)
        try await first.saveDraft(Draft(text: "half"), for: .newPage)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: drafts.path)
        let repository = repository()
        let model = pages(repository)
        await model.load()
        #expect(model.state.value?.days.first?.entries == [page] && model.state.value?.draft == nil)
        let writing = ComposeViewModel(repository: repository, clock: noon)
        await writing.load()
        #expect(writing.state.failure == .unavailable)
        await #expect(throws: JournalFailure.unavailable) { try await repository.saveDraft(Draft(text: "a"), for: .newPage) }

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: drafts.path)
        await model.refresh()
        #expect(model.state.value?.draft?.text == "half")
    }

    // MARK: Screens

    @Test("Pages and Patterns go from failed to empty")
    @MainActor
    func screens() async throws {
        try put(damage, at: journal)
        let repository = repository()
        let model = pages(repository), patterns = PatternsViewModel(repository: repository, clock: noon)
        let following = Task { await patterns.follow() }
        defer { following.cancel() }
        await model.load()
        #expect(model.state.failure == .unreadable)
        #expect(await eventually { patterns.state.failure == .unreadable })
        try setFolder(open: false)
        #expect(await model.startOver() == false)
        #expect(model.state.failure == .unreadable)
        try setFolder(open: true)
        #expect(await model.startOver())
        #expect(model.state == .empty)
        #expect(await eventually { patterns.state == .empty })
    }

    @Test("A journal that opens after all is shown instead")
    @MainActor
    func opensAfterAll() async throws {
        try put(damage, at: journal)
        let model = pages(repository())
        await model.load()
        let page = entry("Back")
        try FileManager.default.removeItem(at: journal)
        try await FileJournalRepository(directory: folder).save(page)
        #expect(await model.startOver())
        #expect(model.state.value?.days.first?.entries == [page])
        #expect(try names() == ["journal.json"])
    }

    @Test("Asking opens over the journal, and closing goes back to it")
    @MainActor
    func asking() {
        let root = RootViewModel(repository: MockJournalRepository())
        root.askToStartOver()
        #expect(root.overlay == .startOver)
        root.closeOverlay()
        #expect(root.overlay == nil)
    }

    @Test("The journal behind -state error can be started over, even once it would open")
    @MainActor
    func staged() async throws {
        let model = pages(MockJournalRepository([entry()], behaviour: .failingReadsUntil(Date().addingTimeInterval(0.2))))
        await model.load()
        #expect(model.state.failure == .unreadable)
        try await Task.sleep(for: .milliseconds(300))
        #expect(await model.startOver())
        #expect(model.state == .empty)
    }

    @Test("An error nobody planned for isn't taken for damage")
    func foreignErrors() {
        #expect(JournalFailure(CocoaError(.fileReadUnknown)) == .unavailable)
    }
}
