import Foundation
import Testing
@testable import Cirrus

let british = Locale(identifier: "en_GB"), american = Locale(identifier: "en_US")
let gmt = Place(id: "test", name: "Test", region: "Nowhere", latitude: 51.4779, longitude: 0, zone: "GMT")

func instant(_ text: String) throws -> Date { try Date(text, strategy: .iso8601) }

/// Waits for something that happens a little later, for as long as ten seconds. It returns as soon as it has.
@MainActor
func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<1000 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

extension Conditions {
    static func made(_ matter: Matter, temperature: Double = 15) -> Conditions {
        var c = StagedWeather.clear.conditions(hoursFromNow: 0)
        c.temperature = temperature
        c.feelsLike = temperature
        switch matter {
        case .clear: c.cloud = 0.1
        case .some: c.cloud = 0.45
        case .broken: c.cloud = 0.75
        case .cloud: c.cloud = 1
        case .fog: c.fog = 0.9
        case .rain: (c.cloud, c.rain, c.fall) = (1, 2, .rain)
        case .snow: (c.cloud, c.rain, c.fall) = (1, 2, .snow)
        case .storm: (c.cloud, c.rain, c.fall, c.thunder) = (1, 6, .rain, 1)
        }
        return c
    }
}

extension Forecast {
    /// Weather hour by hour, with the last kind lasting for `length` hours in all.
    static func made(_ matters: [Conditions.Matter], from start: Date, place: Place = gmt, length: Int = 48) -> Forecast {
        let hours = (0..<length).map { Conditions.made(matters[min($0, matters.count - 1)]) }
        return Forecast(place: place, start: start, hours: hours, updated: start)
    }
}

/// A provider that answers only when told to, for watching what happens in between.
actor LateProvider: ForecastProvider {
    private var waiting: [Place.ID: [CheckedContinuation<Void, Never>]] = [:]
    var asked: [Place.ID] = []

    func forecast(for place: Place, now: Date) async throws -> Forecast {
        asked.append(place.id)
        await withCheckedContinuation { waiting[place.id, default: []].append($0) }
        return SampleForecastProvider.make(for: place, now: now)
    }

    func answer(_ id: Place.ID) {
        waiting[id]?.forEach { $0.resume() }
        waiting[id] = nil
    }
}
