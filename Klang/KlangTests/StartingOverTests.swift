import Foundation
import Testing
@testable import Klang

/// The way out when the log is damaged: a new one, with the old file kept.
struct StartingOverTests {
    private let url = URL.temporaryDirectory.appending(path: "klang-\(UUID().uuidString)/workouts.json")
    private let damage = Data("{\"version\":1,\"sessions\":[{\"na".utf8)

    private var folder: URL { url.deletingLastPathComponent() }

    private func put(_ data: Data) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: url)
    }

    private func names() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    private func repository() -> FileWorkoutRepository {
        FileWorkoutRepository(url: url) { SeedData.make(now: Fixtures.noon, calendar: Fixtures.calendar) }
    }

    /// Shut, nothing can be added to, taken from or renamed in the folder.
    private func setFolder(open: Bool) throws {
        try FileManager.default.setAttributes([.posixPermissions: open ? 0o755 : 0o555], ofItemAtPath: folder.path)
    }

    @Test func theDamagedFileIsKeptAndTheNewLogIsEmptyAndWorks() async throws {
        try put(damage)
        let repository = repository()
        await #expect(throws: RepositoryError.unreadable) { try await repository.sessions() }
        try await repository.startOver()
        #expect(try await repository.sessions().isEmpty, "the seed data must not come back")
        #expect(try await repository.routines().isEmpty)

        let kept = try #require(try names().first { $0 != "workouts.json" })
        #expect(kept.hasPrefix("workouts-unreadable-") && kept.hasSuffix(".json"))
        #expect(try Data(contentsOf: folder.appending(path: kept)) == damage)

        let routine = Fixtures.routine()
        try await repository.save(routine)
        #expect(try await self.repository().routines() == [routine])
        #expect(try await self.repository().sessions().isEmpty)
        #expect(try names().count == 2)
    }

    @Test func aLogThatOpensIsRefused() async throws {
        let routine = Fixtures.routine()
        try await FileWorkoutRepository(url: url).save(routine)
        let before = try Data(contentsOf: url)
        // Once without having read it, and once after.
        let repository = repository()
        await #expect(throws: RepositoryError.stillReadable) { try await repository.startOver() }
        await #expect(throws: RepositoryError.stillReadable) { try await repository.startOver() }
        #expect(try await repository.routines() == [routine])
        #expect(try Data(contentsOf: url) == before)
        #expect(try names() == ["workouts.json"])
    }

    @Test func aFileFromANewerVersionIsLeftAlone() async throws {
        // One this version could decode, and one whose shape it has never seen.
        let familiar = try JSONEncoder().encode(WorkoutData(version: WorkoutData.currentVersion + 1))
        let strange = Data("{\"version\":\(WorkoutData.currentVersion + 1),\"blocks\":[]}".utf8)
        for newer in [familiar, strange] {
            try put(newer)
            let repository = repository()
            await #expect(throws: RepositoryError.fromNewerVersion) { try await repository.sessions() }
            await #expect(throws: RepositoryError.fromNewerVersion) { try await repository.save(Fixtures.routine()) }
            await #expect(throws: RepositoryError.fromNewerVersion) { try await repository.startOver() }
            #expect(try Data(contentsOf: url) == newer)
            #expect(try names() == ["workouts.json"])
        }
    }

    @Test func aFileThePhoneWillNotHandOverIsRefused() async throws {
        try put(damage)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        let repository = repository()
        await #expect(throws: RepositoryError.unavailable) { try await repository.sessions() }
        await #expect(throws: RepositoryError.unavailable) { try await repository.startOver() }
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
        #expect(try Data(contentsOf: url) == damage)
        #expect(try names() == ["workouts.json"])
    }

    @Test func ifTheFileCannotBeMovedNothingChanges() async throws {
        try put(damage)
        let repository = repository()
        try setFolder(open: false)
        await #expect(throws: RepositoryError.writeFailed) { try await repository.startOver() }
        try setFolder(open: true)
        #expect(try Data(contentsOf: url) == damage)
        #expect(try names() == ["workouts.json"])
        await #expect(throws: RepositoryError.unreadable) { try await repository.sessions() }
        try await repository.startOver()
        #expect(try await repository.sessions().isEmpty)
    }

    @Test func ifTheNewLogCannotBeWrittenTheOldFileGoesBack() throws {
        try put(damage)
        #expect(throws: RepositoryError.writeFailed) {
            try FileManager.default.setAside(url) { throw RepositoryError.writeFailed }
        }
        #expect(try Data(contentsOf: url) == damage)
        #expect(try names() == ["workouts.json"])
    }

    @MainActor
    private func app(_ repository: any WorkoutRepository) -> AppModel {
        let device = QuietDevice()
        return AppModel(context: AppContext(repository: repository, screen: device, alerts: device,
                                            calendar: Fixtures.calendar, now: { Fixtures.noon }))
    }

    @Test @MainActor func everyTabGoesFromFailedToEmpty() async throws {
        try put(damage)
        let model = app(repository())
        await model.start.load()
        await model.log.load()
        await model.progress.load()
        #expect(model.start.state.failure == .damaged && model.log.state.failure == .damaged && model.progress.state.failure == .damaged)
        try setFolder(open: false)
        #expect(await model.startOver() == false)
        #expect(model.start.state.failure == .damaged)
        try setFolder(open: true)
        let version = model.dataVersion
        #expect(await model.startOver())
        #expect(model.start.state.isEmpty && model.log.state.isEmpty && model.progress.state.isEmpty)
        #expect(model.dataVersion > version)
    }

    @Test @MainActor func aLogThatOpensAfterAllIsShown() async throws {
        try put(damage)
        let model = app(repository())
        await model.start.load()
        try FileManager.default.removeItem(at: url)
        try await FileWorkoutRepository(url: url).save(Fixtures.routine())
        #expect(await model.startOver())
        #expect(model.start.state.value?.routines.count == 1)
        #expect(try names() == ["workouts.json"])
    }

    @Test @MainActor func theErrorLaunchArgumentCanBeStartedOver() async {
        let model = AppModel(context: .demo(.error))
        await model.start.load()
        #expect(model.start.state.failure == .damaged)
        #expect(await model.startOver())
        #expect(model.start.state.isEmpty)
    }

    @Test func onlyADamagedLogIsCalledDamaged() {
        for error in [RepositoryError.unavailable, .stillReadable, .writeFailed] { #expect(LoadFailure(error) == .unavailable) }
        #expect(LoadFailure(CocoaError(.fileReadUnknown)) == .unavailable)
        #expect(LoadFailure(RepositoryError.fromNewerVersion) == .fromNewerVersion)
        #expect(LoadFailure(RepositoryError.unreadable) == .damaged)
    }
}
