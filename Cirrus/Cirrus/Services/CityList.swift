import Foundation

/// The cities that can be added. A protocol, so that a real search service can take its place.
protocol CityCatalogue: Sendable {
    func cities() async throws -> [Place]
}

/// About two hundred cities that come with the app, with their real positions and time zones.
struct CityList: CityCatalogue {
    /// Read once. Empty only if the file is missing from the app.
    static let bundled: [Place] = {
        guard let file = Bundle.main.url(forResource: "Cities", withExtension: "json"), let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([Place].self, from: data)) ?? []
    }()

    func cities() async throws -> [Place] {
        // The first reading takes a few thousandths of a second, which is still too long for the main thread.
        let all = await Task.detached { Self.bundled }.value
        guard !all.isEmpty else { throw CityError.missing }
        return all
    }
}

enum CityError: Error, Sendable { case missing }
