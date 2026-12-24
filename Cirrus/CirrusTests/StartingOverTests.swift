import SwiftUI
import SkyEngine
import Testing
@testable import Cirrus

extension OnScreen {
    /// The way out when the saved places are damaged: a new file, with the old one kept.
    struct StartingOverTests {
        private let folder = FileManager.default.temporaryDirectory.appending(path: "CirrusTests-\(UUID().uuidString)")
        private let damage = Data("{ \"version\": 1, \"places\": [ { \"na".utf8)
        private var file: URL { folder.appending(path: "atlas.json") }

        private func put(_ data: Data) throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: file)
        }

        private func names() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { !$0.hasPrefix("forecast") }.sorted() }
        private func repository() -> FileAtlasRepository { FileAtlasRepository(folder: folder) { Atlas(places: [SamplePlaces.lisbon]) } }

        /// Shut, nothing can be added to, taken from or renamed in the folder.
        private func setFolder(open: Bool) throws { try FileManager.default.setAttributes([.posixPermissions: open ? 0o755 : 0o555], ofItemAtPath: folder.path) }

        @Test func theDamagedFileIsKeptAndTheNewOneIsEmptyAndWorks() async throws {
            try put(damage)
            let repository = repository()
            await #expect(throws: RepositoryError.unreadable) { try await repository.atlas() }
            try await repository.startOver()
            #expect(try await repository.atlas().places.isEmpty, "the first places must not come back")
            let kept = try #require(try names().first { $0 != "atlas.json" })
            #expect(kept.hasPrefix("atlas-unreadable-") && kept.hasSuffix(".json"))
            #expect(try Data(contentsOf: folder.appending(path: kept)) == damage)
            try await repository.update { $0.places = [SamplePlaces.capeTown] }
            #expect(try await self.repository().atlas().places == [SamplePlaces.capeTown])
            #expect(try names().count == 2)
        }

        @Test func aGoodFileIsRefused() async throws {
            _ = try await repository().atlas()
            let before = try Data(contentsOf: file), repository = repository()
            // Once without having read it, and once after.
            await #expect(throws: RepositoryError.stillReadable) { try await repository.startOver() }
            await #expect(throws: RepositoryError.stillReadable) { try await repository.startOver() }
            #expect(try Data(contentsOf: file) == before)
            #expect(try names() == ["atlas.json"])
        }

        @Test func aFileFromANewerVersionIsRefusedEvenIfItsShapeIsUnknown() async throws {
            let newer = Data("{ \"version\": \(Atlas.currentVersion + 1), \"globes\": [] }".utf8)
            try put(newer)
            await #expect(throws: RepositoryError.fromNewerVersion) { try await repository().startOver() }
            #expect(try Data(contentsOf: file) == newer)
            #expect(try names() == ["atlas.json"])
        }

        @Test func aFileThePhoneWillNotHandOverIsRefused() async throws {
            try put(damage)
            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)
            await #expect(throws: RepositoryError.unavailable) { try await repository().atlas() }
            await #expect(throws: RepositoryError.unavailable) { try await repository().startOver() }
            try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
            #expect(try Data(contentsOf: file) == damage)
            #expect(try names() == ["atlas.json"])
        }

        @Test func ifTheFileCannotBeMovedNothingChanges() async throws {
            try put(damage)
            let repository = repository()
            try setFolder(open: false)
            await #expect(throws: RepositoryError.unwritable) { try await repository.startOver() }
            try setFolder(open: true)
            #expect(try Data(contentsOf: file) == damage)
            #expect(try names() == ["atlas.json"])
            try await repository.startOver()
            #expect(try await repository.atlas().places.isEmpty)
        }

        @Test func ifTheNewFileCannotBeWrittenTheOldOneGoesBack() throws {
            try put(damage)
            #expect(throws: RepositoryError.unwritable) { try FileManager.default.setAside(file) { throw RepositoryError.unwritable } }
            #expect(try Data(contentsOf: file) == damage)
            #expect(try names() == ["atlas.json"])
        }

        @Test func onlyADamagedFileOffersIt() {
            for error in [RepositoryError.unavailable, .fromNewerVersion, .unwritable, .stillReadable] { #expect(!LoadFailure(error).canStartOver) }
            #expect(!LoadFailure(ForecastError.unreachable).canStartOver && !LoadFailure(CityError.missing).canStartOver)
            #expect(LoadFailure(RepositoryError.unreadable).canStartOver)
        }

        @Test @MainActor func theScreenAsksOnceAndThenOpensEmpty() async throws {
            try put(damage)
            let app = AppEnvironment(repository: repository(), provider: MockForecastProvider(), time: SystemTime(), plates: PlateStore(folder: nil))
            let screen = try Hosted(RootView(app: app))
            defer { screen.close() }
            try await screen.press("Start with no places")
            #expect(await eventually { screen.button("Not now") != nil })
            #expect(try names() == ["atlas.json"], "asking must not move anything")
            try await screen.press("Start with no places")
            #expect(await eventually { app.router.sheet == nil && screen.button("Add a place") != nil }, "\(screen.labels)")
            #expect(try names().count == 2)
        }
    }
}
