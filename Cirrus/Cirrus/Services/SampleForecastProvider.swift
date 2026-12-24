import Foundation

/// Invents weather that behaves like weather. It is not a forecast of anything.
///
/// Every number comes from smooth noise that depends only on the place and the hour, so asking twice gives the same
/// answer and yesterday's tomorrow is today. A few simple rules tie the numbers together: fronts bring cloud, only thick
/// cloud rains, cloud keeps days cool and nights mild, and warmth follows the sun a few hours late.
struct SampleForecastProvider: ForecastProvider {
    static let hoursBack = 24
    static let hoursAhead = 240

    func forecast(for place: Place, now: Date) async throws -> Forecast { Self.make(for: place, now: now) }

    /// The first places follow `SampleStory` for two days, so their weather is told from today. Everywhere else depends on
    /// nothing but the place and the hour.
    static func make(for place: Place, now: Date) -> Forecast {
        let first = Int((now.timeIntervalSince1970 / 3600).rounded(.down)) - hoursBack
        let climate = Climate(place), story = SampleStory.of(place.id), midnight = place.calendar.startOfDay(for: now).timeIntervalSince1970 / 3600
        // Warmth remembers the last day or so, so the run starts early and the extra hours are thrown away.
        let lead = 36
        var warmth = 0.0, hours: [Conditions] = []
        for hour in (first - lead)...(first + hoursBack + hoursAhead) {
            let date = Date(timeIntervalSince1970: Double(hour) * 3600)
            var sky = climate.sky(hour), kept: ClosedRange<Double>?
            let told = Double(hour) - midnight
            if let story, let scene = story.scene(at: told) {
                let share = story.share(at: told)
                // Low pressure goes with the cloud that was written, not with the front that would have been there.
                let front = -0.34 + 0.76 * scene.cloud + 0.05 * scene.rain
                sky = Sky(front: sky.front + (front - sky.front) * share, cloud: sky.cloud + (scene.cloud - sky.cloud) * share, rain: sky.rain + (scene.rain - sky.rain) * share, fog: share > 0.02 ? scene.fog * share : nil)
                // Rain without a closed sky would be a contradiction, and mixing two skies can make one.
                if sky.cloud < 0.86 || sky.rain < 0.08 { sky.rain = 0 }
                if share > 0.5 { kept = story.warmth }
            }
            let sun = max(sin(Celestial.sun(at: date, latitude: place.latitude, longitude: place.longitude).height * .pi / 180), 0)
            warmth += (sun * (1 - 0.62 * sky.cloud) - warmth) / 4.5
            if hour >= first { hours.append(climate.conditions(hour, date: date, sky: sky, warmth: warmth, sun: sun, kept: kept)) }
        }
        return Forecast(place: place, start: Date(timeIntervalSince1970: Double(first) * 3600), hours: hours, updated: now)
    }
}

private struct Sky {
    var front: Double
    var cloud: Double
    var rain: Double
    /// Set when it is decided elsewhere. Otherwise fog forms by itself when the air is right for it.
    var fog: Double?
}

/// One place's habits, worked out from where it is.
private struct Climate {
    let place: Place
    let seed: UInt64
    /// How far a place is from the moderating sea, 0.7...1.25. Invented.
    let inland: Double
    /// How often it rains there. Invented, but wetter near the equator and in the middle latitudes.
    let damp: Double

    init(_ place: Place) {
        self.place = place
        seed = place.id.utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        inland = 0.70 + 0.55 * Drift.unit(seed, 1)
        let lat = abs(place.latitude)
        damp = 0.30 * exp(-pow(lat / 12, 2)) + 0.22 * exp(-pow((lat - 55) / 14, 2)) - 0.12 * exp(-pow((lat - 25) / 8, 2)) + 0.16 * Drift.unit(seed, 2) - 0.10
    }

    func sky(_ hour: Int) -> Sky {
        let t = Double(hour)
        let slow = Drift.at(t / 31, seed, 11), quick = Drift.at(t / 9, seed, 12), fine = Drift.at(t / 3.1, seed, 13)
        let front = 0.60 * slow + 0.32 * quick + 0.08 * fine + damp
        let cloud = smooth(-0.34, 0.42, front + 0.05 * fine)
        // Rain needs a nearly closed sky, and falls hardest in the middle of a front.
        let rain = cloud > 0.86 ? pow(max(front - 0.33, 0) / 0.40, 1.4) * 5.5 * (0.75 + 0.5 * quick) : 0
        return Sky(front: front, cloud: cloud, rain: rain < 0.08 ? 0 : rain)
    }

    func conditions(_ hour: Int, date: Date, sky: Sky, warmth: Double, sun: Double, kept: ClosedRange<Double>?) -> Conditions {
        let t = Double(hour), lat = place.latitude, far = abs(lat)
        // Hottest about five weeks after midsummer, on whichever side of the equator this is.
        let year = (date.timeIntervalSince1970 / 86_400 - 208).truncatingRemainder(dividingBy: 365.2425) / 365.2425
        let season = cos(year * 2 * .pi) * (lat < 0 ? -1 : 1)
        let mean = 27.5 - 0.44 * max(far - 10, 0) + season * 0.23 * max(far - 6, 0) * inland
        let spell = Drift.at(t / 84, seed, 14) * (2.5 + far * 0.07)
        let swing = 7 + 9 * inland * (1 - far / 130)
        let free = mean + spell + (warmth - 0.24) * swing * 1.55 - 1.8 * smooth(0, 2.4, sky.rain)
        // Held in but not flat: the hours of a cold day still differ from each other.
        let bound = kept.map { min(max(free, $0.lowerBound), $0.upperBound) } ?? free, temperature = bound + (free - bound) * 0.12

        let gust = 0.5 + 0.5 * Drift.at(t / 14, seed, 15)
        let wind = (1.2 + 7.5 * gust * gust * (0.6 + 0.8 * sky.cloud) + 1.5 * sun) * (1 - 0.75 * (sky.fog ?? 0))
        let humidity = min(max(0.62 + 0.26 * sky.cloud - 0.42 * warmth + (sky.rain > 0 ? 0.10 : 0) + 0.10 * Drift.at(t / 40, seed, 16), 0.18), 0.99)
        // Fog needs still, damp air that has cooled for some hours.
        let still = smooth(5.2, 2.2, wind), cooled = smooth(0.10, 0.01, warmth)
        let fog = sky.rain > 0 ? 0 : sky.fog ?? still * cooled * smooth(0.10, 0.55, Drift.at(t / 26, seed, 17) + 0.12) * smooth(0.95, 0.5, sky.cloud)
        let wet = sky.rain > 0
        let thunder = wet && temperature > 16 ? smooth(1.6, 4.2, sky.rain) * smooth(16, 23, temperature) : 0
        let chance = wet ? min(0.62 + sky.rain * 0.09, 0.98) : 0.55 * smooth(0.05, 0.40, sky.front)
        let feels = temperature < 12 ? temperature - wind * 0.55 * smooth(12, 4, temperature) : temperature + max(temperature - 22, 0) * (humidity - 0.45) * 0.6
        return Conditions(temperature: temperature, feelsLike: feels, cloud: sky.cloud, rain: sky.rain, fall: wet ? (temperature < 1 ? .snow : .rain) : .none,
                          chance: chance, thunder: thunder, fog: fog, wind: wind, windFrom: (240 + 110 * Drift.at(t / 45, seed, 18) + 360).truncatingRemainder(dividingBy: 360),
                          humidity: humidity, pressure: 1016 - 15 * sky.front + 6 * Drift.at(t / 120, seed, 19), visibility: max(0.2, (28 - 14 * sky.cloud) / (1 + sky.rain * 0.9) * (1 - 0.97 * fog)))
    }

    private func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(max((x - a) / (b - a), 0), 1)
        return t * t * (3 - 2 * t)
    }
}

/// Smooth, repeatable wandering between -1 and 1.
private enum Drift {
    static func unit(_ seed: UInt64, _ n: Int64) -> Double {
        var x = seed ^ (UInt64(bitPattern: n) &* 0x9E37_79B9_7F4A_7C15)
        x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
        x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((x ^ (x >> 31)) >> 11) / Double(1 << 53)
    }

    static func at(_ t: Double, _ seed: UInt64, _ channel: Int64) -> Double {
        let i = t.rounded(.down), f = t - i, base = Int64(i) &* 64 &+ channel
        func point(_ k: Int64) -> Double { unit(seed, base &+ k &* 64) * 2 - 1 }
        // A cubic through four points: no corner at the hour where one stretch meets the next.
        let a = point(-1), b = point(0), c = point(1), d = point(2)
        return min(max(b + 0.5 * f * (c - a + f * (2 * a - 5 * b + 4 * c - d + f * (3 * (b - c) + d - a))), -1), 1)
    }
}
