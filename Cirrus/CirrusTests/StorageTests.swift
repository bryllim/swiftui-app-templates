import Foundation
import Testing
@testable import Cirrus

struct StorageTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "CirrusTests-\(UUID().uuidString)")
    private func repository() -> FileAtlasRepository { FileAtlasRepository(folder: folder) { Atlas(places: [SamplePlaces.lisbon, SamplePlaces.capeTown]) } }

    @Test func aNewAppStartsWithTheFirstPlaces() async throws { #expect(try await repository().atlas().places.map(\.id) == ["lisbon", "cape-town"]) }

    @Test func changesSurviveARelaunch() async throws {
        try await repository().update { atlas in
            atlas.places.reverse()
            atlas.openID = "cape-town"
            atlas.units.wind = .knots
        }
        let again = try await repository().atlas()
        #expect(again.places.map(\.id) == ["cape-town", "lisbon"])
        #expect(again.open?.id == "cape-town")
        #expect(again.units.wind == .knots)
    }

    @Test func aDamagedFileIsReportedAndNeverWrittenOver() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "atlas.json"), damaged = Data("{ not json".utf8)
        try damaged.write(to: file)
        await #expect(throws: RepositoryError.unreadable) { try await repository().atlas() }
        await #expect(throws: RepositoryError.unreadable) { try await repository().update { $0.places = [] } }
        #expect(try Data(contentsOf: file) == damaged)
    }

    @Test func aFileFromANewerAppIsLeftAlone() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(Atlas(version: 99)).write(to: folder.appending(path: "atlas.json"))
        await #expect(throws: RepositoryError.fromNewerVersion) { try await repository().atlas() }
    }

    @Test func aFolderThatCannotBeWrittenIsReported() async throws {
        // A file stands where the folder should be.
        try Data().write(to: folder)
        await #expect(throws: RepositoryError.unwritable) { try await repository().update { $0.places = [] } }
    }

    @Test func theLastWeatherIsKept() async throws {
        let forecast = SampleForecastProvider.make(for: SamplePlaces.lisbon, now: Date(timeIntervalSince1970: 1_798_200_000))
        await repository().keep(forecast)
        #expect(await repository().lastForecast(for: "lisbon")?.hours.count == forecast.hours.count)
        #expect(await repository().lastForecast(for: "oslo") == nil)
    }

    @Test func removingTheOpenPlaceFallsBackToTheFirst() {
        var atlas = Atlas(places: [SamplePlaces.lisbon, SamplePlaces.capeTown], openID: "cape-town")
        atlas.places.removeLast()
        #expect(atlas.open?.id == "lisbon")
    }
}
