import Foundation
import Observation

@MainActor
@Observable
final class SettingsViewModel {
    /// What the sheet shows: the units, and one real reading in them.
    struct Content: Equatable {
        var units: Units
        var sample: Sample?
    }

    struct Sample: Equatable {
        var place: String
        /// "18°, wind 14 km/h, 1016 hPa, 2.4 mm of rain today", with "no rain today" on a dry one.
        var text: String
    }

    private(set) var state = LoadState<Content>.loading
    private(set) var notice: String?

    private let repository: any AtlasRepository
    private let provider: any ForecastProvider
    private let time: any TimeSource
    private let locale: Locale
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private var forecast: Forecast?

    init(repository: any AtlasRepository, provider: any ForecastProvider, time: any TimeSource, locale: Locale = .autoupdatingCurrent) {
        self.repository = repository
        self.provider = provider
        self.time = time
        self.locale = locale
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let atlas = try await repository.atlas()
            if let place = atlas.open {
                // Units can be chosen without any weather, so a failure here only leaves the example out.
                forecast = await repository.lastForecast(for: place.id)
                if forecast == nil { forecast = try? await provider.forecast(for: place, now: time.now) }
            } else {
                forecast = nil
            }
            state = .loaded(content(atlas.units))
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    private func content(_ units: Units) -> Content {
        guard let forecast, let now = forecast.at(time.now) else { return Content(units: units) }
        let remarks = Remarks(units: units, wording: Wording(zone: forecast.place.timeZone, locale: locale))
        let rain = Almanac.days(forecast, from: time.now).first?.rain ?? 0, fallen = rain < 0.05 ? "no rain today" : "\(remarks.rain(rain)) of rain today"
        return Content(units: units, sample: Sample(place: forecast.place.name, text: "\(remarks.degrees(now.temperature)), wind \(remarks.wind(now.wind)), \(remarks.pressure(now.pressure)), \(fallen)"))
    }

    /// Shows the choice at once and puts it back if it could not be kept.
    func set<Unit: Sendable & Equatable>(_ unit: WritableKeyPath<Units, Unit> & Sendable, to value: Unit) async {
        guard var units = state.value?.units, units[keyPath: unit] != value else { return }
        let before = units
        units[keyPath: unit] = value
        state = .loaded(content(units))
        do {
            try await repository.update { $0.units[keyPath: unit] = value }
            notice = nil
            onChange()
        } catch {
            state = .loaded(content(before))
            notice = "That could not be saved. Your units are as they were."
        }
    }
}
