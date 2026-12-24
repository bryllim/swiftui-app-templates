import Foundation
import Testing
@testable import Lacquer

struct StorageTests {
    private let url = Stage.file()
    private let damage = Data("{ \"version\": 1, \"mixes\": [ { \"tit".utf8)
    private var folder: URL { url.deletingLastPathComponent() }

    private func repository(first: Library = SampleLibrary.make(now: Stage.evening)) -> FileLibraryRepository {
        FileLibraryRepository(url: url, catalogue: Catalogue.albums) { first }
    }

    private func put(_ data: Data) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: url)
    }

    private func names() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() }
    private func setFolder(open: Bool) throws { try FileManager.default.setAttributes([.posixPermissions: open ? 0o755 : 0o555], ofItemAtPath: folder.path) }

    @Test func everythingComesBack() async throws {
        var library = SampleLibrary.make(now: Stage.evening)
        library.queue.play(["lamplit/1", "lamplit/2"], startingAt: 1)
        (library.position, library.speed, library.onDeck) = (41.5, .fortyFive, "lamplit")
        let wanted = library
        try await repository().update { $0 = wanted }
        #expect(try await repository().library() == wanted)
    }

    @Test func anOlderFileKeepsWhatItHas() async throws {
        let mix = Mix(id: UUID(), title: "Kept", tracks: ["lamplit/1"], made: Stage.evening)
        let mixes = String(decoding: try JSONEncoder().encode([mix]), as: UTF8.self)
        try put(Data("{ \"mixes\": \(mixes) }".utf8))
        let library = try await repository().library()
        #expect(library.mixes == [mix] && library.speed == .thirtyThree && library.plays.isEmpty && library.version == Library.currentVersion)
    }

    @Test func changesAreMadeOneAfterAnother() async throws {
        let repository = repository(first: Library())
        await withTaskGroup(of: Void.self) { group in
            for number in 0..<50 { group.addTask { _ = try? await repository.update { $0.removed.insert("\(number)") } } }
        }
        #expect(try await self.repository().library().removed.count == 50)
    }

    // MARK: Starting over

    @Test func aDamagedFileIsKeptAndTheNewLibraryWorks() async throws {
        try put(damage)
        let repository = repository()
        await #expect(throws: LibraryFault.damaged) { try await repository.library() }
        await #expect(throws: LibraryFault.damaged) { try await repository.update { $0.position = 1 } }
        #expect(try Data(contentsOf: url) == damage, "nothing writes over a file that can't be read")
        try await repository.startOver()
        #expect(try await repository.library() == Library(), "the samples do not come back")
        #expect(try await repository.albums().count == Catalogue.albums.count, "the records do")
        let kept = try #require(try names().first { $0 != "library.json" })
        #expect(kept.hasPrefix("library-damaged-") && kept.hasSuffix(".json"))
        #expect(try Data(contentsOf: folder.appending(path: kept)) == damage)
        try await repository.update { $0.position = 12 }
        #expect(try await self.repository().library().position == 12)
        #expect(try names().count == 2)
    }

    @Test func aGoodFileIsRefused() async throws {
        _ = try await repository().library()
        let before = try Data(contentsOf: url), repository = repository()
        // Once before it has been read, and once after.
        await #expect(throws: LibraryFault.stillReadable) { try await repository.startOver() }
        await #expect(throws: LibraryFault.stillReadable) { try await repository.startOver() }
        #expect(try Data(contentsOf: url) == before && names() == ["library.json"])
    }

    @Test func aFileFromANewerVersionIsRefused() async throws {
        let newer = Data("{ \"version\": \(Library.currentVersion + 1), \"crates\": {} }".utf8)
        try put(newer)
        let repository = repository()
        await #expect(throws: LibraryFault.fromNewerVersion) { try await repository.library() }
        await #expect(throws: LibraryFault.fromNewerVersion) { try await repository.startOver() }
        #expect(try Data(contentsOf: url) == newer && names() == ["library.json"])
    }

    @Test func aFileThePhoneWillNotHandOverIsRefused() async throws {
        try put(damage)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        let repository = repository()
        await #expect(throws: LibraryFault.unavailable) { try await repository.library() }
        await #expect(throws: LibraryFault.unavailable) { try await repository.startOver() }
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
        #expect(try Data(contentsOf: url) == damage && names() == ["library.json"])
    }

    @Test func ifTheFileCannotBeMovedNothingChanges() async throws {
        try put(damage)
        let repository = repository()
        try setFolder(open: false)
        await #expect(throws: LibraryFault.unwritable) { try await repository.startOver() }
        try setFolder(open: true)
        #expect(try Data(contentsOf: url) == damage && names() == ["library.json"])
        try await repository.startOver()
        #expect(try await repository.library() == Library())
    }

    @Test func ifTheNewFileCannotBeWrittenTheOldOneGoesBack() throws {
        try put(damage)
        #expect(throws: LibraryFault.unwritable) { try FileManager.default.setAside(url) { throw LibraryFault.unwritable } }
        #expect(try Data(contentsOf: url) == damage && names() == ["library.json"])
    }

    @Test @MainActor func theAppGetsOutOfItsDeadEnd() async throws {
        try put(damage)
        let app = AppEnvironment(repository: repository(), recordPlayer: SilentPlayer(room: nil))
        await app.shelf.load()
        #expect(app.shelf.state.failure == .damaged)
        await app.shelf.load()
        #expect(app.shelf.state.failure == .damaged, "trying again can never help")
        try setFolder(open: false)
        #expect(await app.shelf.startOver() == false)
        #expect(app.shelf.state.failure == .damaged)
        try setFolder(open: true)
        #expect(await app.shelf.startOver())
        #expect(app.shelf.albums.count == Catalogue.albums.count)
        await app.mixes.load()
        #expect(app.mixes.state.isEmpty)
    }
}
