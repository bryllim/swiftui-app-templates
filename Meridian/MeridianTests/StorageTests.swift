import Foundation
import Testing
@testable import Meridian

struct StorageTests {
    @Test func theFirstLaunchIsSeededAndKept() async throws {
        let url = Stage.temporaryFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let first = try await FileTripRepository(url: url) { Stage.samples }.logbook()
        #expect(first == Stage.samples)
        #expect(try await FileTripRepository(url: url) { Logbook() }.logbook() == first, "the seed is used once")
    }

    @Test func everyChangeIsOnDiskBeforeItIsDone() async throws {
        let url = Stage.temporaryFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let repository = FileTripRepository(url: url) { Stage.samples }
        func onDisk() throws -> Logbook { try JSONDecoder.logbook.decode(Logbook.self, from: Data(contentsOf: url)) }
        try await repository.update(SampleTrips.japanID) { $0.name = "Winter" }
        #expect(try onDisk().trip(SampleTrips.japanID)?.name == "Winter")
        try await repository.delete(SampleTrips.lisbonID)
        #expect(try onDisk().trips.count == 2)
        try await repository.add(Stage.trip([]))
        try await repository.updateSettings { $0.units = .miles }
        #expect(try onDisk().trips.count == 3 && onDisk().settings.units == .miles)
        #expect(try onDisk() == (try await repository.logbook()))
    }

    @Test(arguments: ["not json", #"{"version": 2, "trips": [], "settings": {"appearance":"dark","clock":"system","units":"miles","currency":"GBP","hapticsEnabled":true}}"#])
    func aFileThatCannotBeReadIsNeverOverwritten(text: String) async throws {
        let url = Stage.temporaryFile(), data = Data(text.utf8)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        let repository = FileTripRepository(url: url) { Stage.samples }
        await #expect(throws: RepositoryError.unreadable) { try await repository.logbook() }
        await #expect(throws: RepositoryError.unreadable) { try await repository.add(Stage.trip([])) }
        #expect(try Data(contentsOf: url) == data)
    }

    // MARK: Starting over

    private func damaged(_ text: String = "not json") throws -> (url: URL, data: Data) {
        let url = Stage.temporaryFile(), data = Data(text.utf8)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        return (url, data)
    }

    private func files(beside url: URL) throws -> [URL] { try FileManager.default.contentsOfDirectory(at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil) }

    @Test func startingOverKeepsTheOldFileByteForByte() async throws {
        let (url, data) = try damaged("{ \"trips\": [ half a trip \u{1F9ED}")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let repository = FileTripRepository(url: url) { Stage.samples }
        await #expect(throws: RepositoryError.unreadable) { try await repository.logbook() }
        var changes = await repository.changes().makeAsyncIterator()
        try await repository.startOver()
        #expect(await changes.next() != nil, "no screen would know")
        #expect(try await repository.logbook() == Logbook())
        #expect(try await FileTripRepository(url: url) { Stage.samples }.logbook() == Logbook(), "not the samples again")
        let aside = try #require(try files(beside: url).first { $0.lastPathComponent != url.lastPathComponent })
        #expect(try Data(contentsOf: aside) == data)
        #expect(aside.lastPathComponent.hasPrefix("logbook-unreadable-20"), "\(aside.lastPathComponent)")
    }

    /// Twice within a second, so both would have the same name.
    @Test func nothingPutAsideIsEverReplaced() async throws {
        let (url, first) = try damaged("first")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try await FileTripRepository(url: url) { Logbook() }.startOver()
        let second = Data("second".utf8)
        try second.write(to: url)
        try await FileTripRepository(url: url) { Logbook() }.startOver()
        let kept = try files(beside: url).filter { $0.lastPathComponent != url.lastPathComponent }.map { try Data(contentsOf: $0) }
        #expect(Set(kept) == [first, second])
    }

    @Test func aGoodFileIsNotPutAside() async throws {
        let url = Stage.temporaryFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        _ = try await FileTripRepository(url: url) { Stage.samples }.logbook()
        let data = try Data(contentsOf: url), repository = FileTripRepository(url: url) { Logbook() }
        await #expect(throws: RepositoryError.readable) { try await repository.startOver() }
        #expect(try Data(contentsOf: url) == data && files(beside: url).count == 1)
        #expect(try await repository.logbook() == Stage.samples)
    }

    @Test func aMoveThatFailsChangesNothing() async throws {
        let (url, data) = try damaged(), folder = url.deletingLastPathComponent()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
            try? FileManager.default.removeItem(at: folder)
        }
        let repository = FileTripRepository(url: url) { Stage.samples }
        await #expect(throws: RepositoryError.unwritable) { try await repository.startOver() }
        #expect(try Data(contentsOf: url) == data && files(beside: url).count == 1)
        await #expect(throws: RepositoryError.unreadable) { try await repository.logbook() }
    }

    @Test func aFileThatOnlyWillNotOpenIsNotCalledUnreadable() async throws {
        let (url, _) = try damaged()
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let repository = FileTripRepository(url: url) { Stage.samples }
        await #expect(throws: RepositoryError.unavailable) { try await repository.logbook() }
        await #expect(throws: RepositoryError.unavailable) { try await repository.startOver() }
        #expect(!LoadFailure(RepositoryError.unavailable).canStartOver && LoadFailure(RepositoryError.unreadable).canStartOver)
    }

    @Test func aFolderThatCannotBeWrittenIsReported() async throws {
        // A file where the folder should be.
        let blocked = Stage.temporaryFile().deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: blocked) }
        try FileManager.default.createDirectory(at: blocked.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: blocked)
        await #expect(throws: RepositoryError.unwritable) { try await FileTripRepository(url: blocked.appending(path: "logbook.json")) { Logbook() }.logbook() }
    }

    @Test(arguments: [true, false])
    func bothRepositoriesKeepTheSameRules(onDisk: Bool) async throws {
        let url = Stage.temporaryFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let repository: any TripRepository = onDisk ? FileTripRepository(url: url) { Stage.samples } : MockTripRepository(Stage.samples)
        var changes = await repository.changes().makeAsyncIterator()
        let renamed = try await repository.update(SampleTrips.japanID) { $0.name = "Winter" }
        #expect(renamed.name == "Winter")
        #expect(await changes.next() != nil)
        await #expect(throws: RepositoryError.tripMissing) { try await repository.update(UUID()) { $0.name = "" } }
        await #expect(throws: RepositoryError.tripMissing) { try await repository.delete(UUID()) }
        #expect(try await repository.logbook().trips.count == 3)
    }

    @Test func twoEditsAtOnceBothLast() async throws {
        let repository = MockTripRepository(Stage.samples)
        await withTaskGroup(of: Void.self) { group in
            for number in 0..<20 { group.addTask { _ = try? await repository.update(SampleTrips.japanID) { $0.papers.append(Paper(id: UUID(), title: "\(number)")) } } }
        }
        #expect(try await repository.logbook().trip(SampleTrips.japanID)?.papers.count == 24)
    }

    @Test func samplesAreTheSameEveryTime() {
        #expect(SampleTrips.make(today: Stage.today) == Stage.samples)
        var ids: [UUID] = []
        for trip in Stage.samples.trips {
            ids += [trip.id]
            ids += trip.items.map(\.id)
            ids += trip.papers.map(\.id)
            ids += trip.bags.map(\.id)
            ids += trip.bags.flatMap(\.things).map(\.id)
            ids += trip.expenses.map(\.id)
        }
        #expect(Set(ids).count == ids.count)
        for item in Stage.samples.trips.flatMap(\.items) {
            #expect(item.duration > 0 && Atlas.place(item.from) != nil, "\(item.title)")
            #expect(item.kind.isTravel == (item.to != nil))
        }
    }
}
