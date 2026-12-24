import Foundation

enum Fall: String, Codable, Sendable { case none, rain, snow }

/// The weather at one moment. Metric throughout; units are chosen when it is shown.
struct Conditions: Codable, Equatable, Sendable {
    var temperature: Double
    var feelsLike: Double
    /// Share of the sky that is covered, 0...1.
    var cloud: Double
    /// Millimetres an hour.
    var rain: Double
    var fall: Fall
    /// Chance of rain or snow in the hour, 0...1.
    var chance: Double
    /// How close it is to a thunderstorm, 0...1.
    var thunder: Double
    /// 0 clear to 1 thick fog.
    var fog: Double
    /// Metres a second, and the direction it blows from in degrees.
    var wind: Double
    var windFrom: Double
    var humidity: Double
    /// Hectopascals at sea level.
    var pressure: Double
    /// Kilometres.
    var visibility: Double

    /// The one word for it. The steps between amounts of cloud are where the cloud in the window changes, so that the
    /// sentence never says clear under a sky that is not.
    enum Matter: String, Codable, Sendable {
        case storm, snow, rain, fog, cloud, broken, some, clear
        var isWet: Bool { self == .storm || self == .snow || self == .rain }
    }

    var matter: Matter {
        if rain >= 0.12 { return thunder > 0.45 ? .storm : fall == .snow ? .snow : .rain }
        if fog > 0.4 { return .fog }
        return cloud > 0.86 ? .cloud : cloud > 0.62 ? .broken : cloud > 0.26 ? .some : .clear
    }

    /// Part of the way from this to a later moment.
    func blended(with next: Conditions, _ t: Double) -> Conditions {
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        var turn = next.windFrom - windFrom
        if turn > 180 { turn -= 360 } else if turn < -180 { turn += 360 }
        let wet: Fall = fall == next.fall ? fall : (fall == .none ? next.fall : next.fall == .none ? fall : t < 0.5 ? fall : next.fall)
        return Conditions(temperature: mix(temperature, next.temperature), feelsLike: mix(feelsLike, next.feelsLike), cloud: mix(cloud, next.cloud),
                          rain: mix(rain, next.rain), fall: wet, chance: mix(chance, next.chance), thunder: mix(thunder, next.thunder), fog: mix(fog, next.fog),
                          wind: mix(wind, next.wind), windFrom: (windFrom + turn * t + 360).truncatingRemainder(dividingBy: 360),
                          humidity: mix(humidity, next.humidity), pressure: mix(pressure, next.pressure), visibility: mix(visibility, next.visibility))
    }
}

/// Weather for one place, hour by hour, from a few hours ago to ten days ahead.
struct Forecast: Codable, Equatable, Sendable {
    var place: Place
    /// The first hour, on the hour.
    var start: Date
    var hours: [Conditions]
    /// When it was fetched, for saying how old it is.
    var updated: Date

    var end: Date { start.addingTimeInterval(Double(max(hours.count - 1, 0)) * 3600) }

    /// The weather at any instant, moving evenly between the hours. Outside the forecast its nearest hour is used.
    func at(_ date: Date) -> Conditions? {
        guard let last = hours.indices.last else { return nil }
        let place = min(max(date.timeIntervalSince(start) / 3600, 0), Double(last)), i = Int(place)
        return i == last ? hours[last] : hours[i].blended(with: hours[i + 1], place - Double(i))
    }

    func date(of hour: Int) -> Date { start.addingTimeInterval(Double(hour) * 3600) }

    /// Hours beginning inside a span, with when each begins.
    func hours(from: Date, to: Date) -> [(date: Date, conditions: Conditions)] {
        hours.indices.lazy.map { (date(of: $0), hours[$0]) }.filter { $0.0 >= from && $0.0 < to }
    }
}
