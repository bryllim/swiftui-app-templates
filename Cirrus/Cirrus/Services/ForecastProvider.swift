import Foundation

enum ForecastError: Error, Sendable { case unreachable }

/// Where weather comes from. The app ships with `SampleForecastProvider`, which invents it. To show real weather,
/// write one type that fetches it (from WeatherKit, say) and fills in a `Forecast`; nothing else has to change.
protocol ForecastProvider: Sendable {
    func forecast(for place: Place, now: Date) async throws -> Forecast
}
