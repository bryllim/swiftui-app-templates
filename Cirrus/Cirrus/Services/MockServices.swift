#if DEBUG
import Foundation

/// An atlas in memory, for previews, tests and launch arguments. Nothing it is told reaches the disk.
actor MockAtlasRepository: AtlasRepository {
    private var stored: Atlas
    private var forecasts: [Place.ID: Forecast] = [:]
    /// Reading fails until this moment, and then works, so that trying again can be seen to work.
    private var failsReadingUntil: Date
    private let failure: RepositoryError
    private let failsWriting: Bool
    private let stalls: Bool

    init(_ atlas: Atlas, failsReadingUntil: Date = .distantPast, failure: RepositoryError = .unavailable, failsWriting: Bool = false, stalls: Bool = false, last: Forecast? = nil) {
        stored = atlas
        self.failsReadingUntil = failsReadingUntil
        self.failure = failure
        self.failsWriting = failsWriting
        self.stalls = stalls
        if let last { forecasts[last.place.id] = last }
    }

    func atlas() async throws -> Atlas {
        if stalls { try await Task.sleep(for: .seconds(86_400)) }
        if Date() < failsReadingUntil { throw failure }
        return stored
    }

    @discardableResult
    func update(_ change: @escaping @Sendable (inout Atlas) -> Void) throws -> Atlas {
        if failsWriting { throw RepositoryError.unwritable }
        change(&stored)
        return stored
    }

    func startOver() throws {
        guard Date() < failsReadingUntil, failure == .unreadable else { throw RepositoryError.stillReadable }
        if failsWriting { throw RepositoryError.unwritable }
        (failsReadingUntil, stored) = (.distantPast, Atlas())
    }

    func lastForecast(for id: Place.ID) -> Forecast? { forecasts[id] }
    func keep(_ forecast: Forecast) { forecasts[forecast.place.id] = forecast }
}

/// One kind of day held still, so any weather can be looked at in any light.
enum StagedWeather: String, CaseIterable, Sendable {
    case clear, fair, broken, overcast, rain, storm, snow, fog
    /// Changes through the day: fair, then rain in the afternoon, then clearing.
    case turning

    func conditions(hoursFromNow t: Double) -> Conditions {
        var c = Conditions(temperature: 17, feelsLike: 17, cloud: 0.45, rain: 0, fall: .none, chance: 0.05, thunder: 0, fog: 0, wind: 3.4, windFrom: 260,
                           humidity: 0.58, pressure: 1018, visibility: 24)
        c.temperature += 4 * sin((t + 3) / 24 * 2 * .pi)
        switch self {
        case .clear: c.cloud = 0.08
        case .fair: break
        case .broken: c.cloud = 0.72
        case .overcast: (c.cloud, c.chance) = (1, 0.3)
        case .rain: (c.cloud, c.rain, c.fall, c.chance) = (1, 2.4, .rain, 0.9)
        case .storm: (c.cloud, c.rain, c.fall, c.chance, c.thunder, c.temperature) = (1, 7, .rain, 0.95, 1, c.temperature + 6)
        case .snow: (c.cloud, c.rain, c.fall, c.chance, c.temperature) = (1, 1.6, .snow, 0.9, c.temperature - 19)
        case .fog: (c.cloud, c.fog, c.temperature, c.wind) = (0.4, 0.95, c.temperature - 8, 0.8)
        case .turning:
            let wet = max(0, 1 - pow((t - 6) / 2.6, 2)), near = max(0, min(1, 1 - (abs(t - 6) - 2.4) / 3))
            (c.cloud, c.rain, c.fall, c.chance) = (0.42 + 0.58 * near, wet * 3.2, wet > 0 ? .rain : .none, wet > 0 ? 0.9 : 0.1)
        }
        c.feelsLike = c.temperature
        return c
    }
}

/// The real list of cities, or none for a while.
struct MockCityList: CityCatalogue {
    var failsUntil = Date.distantPast
    var stalls = false

    func cities() async throws -> [Place] {
        if stalls { try await Task.sleep(for: .seconds(86_400)) }
        if Date() < failsUntil { throw CityError.missing }
        return try await CityList().cities()
    }
}

struct MockForecastProvider: ForecastProvider {
    enum Behaviour: Sendable {
        case normal
        /// Never answers.
        case stalled
        /// Fails until a moment, then recovers, so that trying again can be seen to work.
        case failingUntil(Date)
    }

    /// Places that fail whatever the behaviour, for seeing one failure among others.
    var unreachable: Set<Place.ID> = []

    var weather: StagedWeather?
    var behaviour = Behaviour.normal

    func forecast(for place: Place, now: Date) async throws -> Forecast {
        if unreachable.contains(place.id) { throw ForecastError.unreachable }
        switch behaviour {
        case .normal: break
        case .stalled: try await Task.sleep(for: .seconds(86_400))
        case .failingUntil(let end): if Date() < end { throw ForecastError.unreachable }
        }
        guard let weather else { return SampleForecastProvider.make(for: place, now: now) }
        return Self.make(weather, for: place, now: now)
    }

    static func make(_ weather: StagedWeather, for place: Place, now: Date) -> Forecast {
        let first = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 3600).rounded(.down) * 3600 - Double(SampleForecastProvider.hoursBack) * 3600)
        let hours = (0...SampleForecastProvider.hoursBack + SampleForecastProvider.hoursAhead).map { weather.conditions(hoursFromNow: Double($0 - SampleForecastProvider.hoursBack)) }
        return Forecast(place: place, start: first, hours: hours, updated: now)
    }
}
#endif
