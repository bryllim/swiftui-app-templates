@testable import Facet
import Foundation
import Testing

/// The way out when the library is damaged: an empty one, with the old file kept.
struct StartingOverTests {
    private let url = Bench.temporaryFile()
    private let damage = Data(#"{"version":1,"decks":[{"na"#.utf8)
    private var folder: URL { url.deletingLastPathComponent() }

    private func put(_ data: Data) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: url)
    }

    private func names() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() }

    private func repository() -> FileLibraryRepository { FileLibraryRepository(url: url) { Bench.samples } }

    private func setAccess(_ permissions: Int, _ item: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: item.path)
    }

    /// Neither reading nor changing touches a file that makes no sense.
    @Test(arguments: ["not json", "", #"{"version":1,"decks":[{"na"#, #"{"decks":7}"#])
    func aDamagedFileIsLeftAlone(text: String) async throws {
        try put(Data(text.utf8))
        let repository = repository()
        await #expect(throws: RepositoryError.unreadable) { try await repository.library() }
        await #expect(throws: RepositoryError.unreadable) { try await repository.update { $0.decks = [] } }
        #expect(try Data(contentsOf: url) == Data(text.utf8))
    }

    @Test func theDamagedFileIsKeptAndTheNewLibraryIsEmptyAndWorks() async throws {
        try put(damage)
        let repository = repository()
        try await repository.startOver()
        #expect(try await repository.library() == Library(), "the samples must not come back")
        let kept = try #require(try names().first { $0 != "library.json" })
        #expect(kept.hasPrefix("library-unreadable-") && kept.hasSuffix(".json"))
        #expect(try Data(contentsOf: folder.appending(path: kept)) == damage)
        let deck = Bench.deck(["uno"])
        try await repository.update { $0.decks.append(deck) }
        #expect(try await self.repository().library().decks == [deck])
        #expect(try names().count == 2)
    }

    @Test func aLibraryThatOpensIsRefused() async throws {
        _ = try await repository().library()
        let before = try Data(contentsOf: url), repository = repository()
        // Once without having read it, and once after.
        await #expect(throws: RepositoryError.stillReadable) { try await repository.startOver() }
        await #expect(throws: RepositoryError.stillReadable) { try await repository.startOver() }
        #expect(try await repository.library() == Bench.samples)
        #expect(try Data(contentsOf: url) == before)
        #expect(try names() == ["library.json"])
    }

    @Test func aFileFromANewerVersionIsRefusedEvenIfItsShapeIsUnknown() async throws {
        let newer = Data(#"{"version":\#(Library.currentVersion + 1),"stones":[]}"#.utf8)
        try put(newer)
        let repository = repository()
        await #expect(throws: RepositoryError.fromNewerVersion) { try await repository.library() }
        await #expect(throws: RepositoryError.fromNewerVersion) { try await repository.startOver() }
        #expect(try Data(contentsOf: url) == newer)
        #expect(try names() == ["library.json"])
    }

    @Test func aFileThePhoneWillNotHandOverIsRefused() async throws {
        try put(damage)
        try setAccess(0o000, url)
        let repository = repository()
        await #expect(throws: RepositoryError.unavailable) { try await repository.library() }
        await #expect(throws: RepositoryError.unavailable) { try await repository.startOver() }
        try setAccess(0o644, url)
        #expect(try Data(contentsOf: url) == damage)
        #expect(try names() == ["library.json"])
    }

    @Test func ifTheFileCannotBeMovedNothingChanges() async throws {
        try put(damage)
        let repository = repository()
        try setAccess(0o555, folder)
        await #expect(throws: RepositoryError.unwritable) { try await repository.startOver() }
        try setAccess(0o755, folder)
        #expect(try Data(contentsOf: url) == damage)
        #expect(try names() == ["library.json"])
    }

    @Test func ifTheNewLibraryCannotBeWrittenTheOldFileGoesBack() throws {
        try put(damage)
        #expect(throws: RepositoryError.unwritable) {
            try FileManager.default.setAside(url) { throw RepositoryError.unwritable }
        }
        #expect(try Data(contentsOf: url) == damage)
        #expect(try names() == ["library.json"])
    }

    @Test func onlyADamagedLibraryOffersIt() {
        #expect(LoadFailure(RepositoryError.unreadable).canStartOver)
        for error in [RepositoryError.unavailable, .fromNewerVersion, .stillReadable, .unwritable, .deckMissing, .cardMissing] {
            #expect(!LoadFailure(error).canStartOver)
        }
        #expect(!LoadFailure(RepositoryError.fromNewerVersion).canRetry)
    }

    @Test @MainActor func aLibraryThatOpensAfterAllIsKeptAndShown() async throws {
        let repository = Bench.repository(), model = StartOverViewModel(repository: repository)
        #expect(await model.startOver())
        #expect(try await repository.library() == Bench.samples && model.problem == nil)
    }
}
