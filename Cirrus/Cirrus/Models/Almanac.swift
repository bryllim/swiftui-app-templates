import Foundation

/// One day of a forecast, on the calendar of the place.
struct DaySummary: Identifiable, Equatable, Sendable {
    /// Midnight there.
    var date: Date
    var low: Double
    var high: Double
    /// Highest chance of rain or snow in any hour.
    var chance: Double
    /// Millimetres in all.
    var rain: Double
    /// The weather to remember the day by.
    var matter: Conditions.Matter

    var id: Date { date }
}

/// Everything the detail page draws, worked out for one instant: the numbers only, with no words and no units.
struct Almanac: Equatable, Sendable {
    struct Hour: Equatable, Sendable, Identifiable {
        var date: Date
        var temperature: Double
        var rain: Double
        var id: Date { date }
    }

    struct Height: Equatable, Sendable {
        var date: Date
        var degrees: Double
    }

    var date: Date
    var place: Place
    var conditions: Conditions
    /// The next twenty-four hours, one an hour, from the instant itself.
    var hours: [Hour]
    /// Millimetres an hour for each of the next sixty minutes.
    var minutes: [Double]
    var days: [DaySummary]
    var sun: SunTimes
    /// The sun and moon through the whole day, every twenty minutes.
    var sunPath: [Height]
    var moonPath: [Height]
    /// 0 new, 0.5 full.
    var moonPhase: Double
    var ultraviolet: Double
    /// The day's highest, and when.
    var strongest: (value: Double, date: Date)
    /// Hours of the day during which bare skin should be covered.
    var burning: ClosedRange<Date>?
    /// Hectopascals the pressure moves in the next six hours.
    var pressureChange: Double

    init?(_ forecast: Forecast, at date: Date, now: Date) {
        guard let conditions = forecast.at(date) else { return nil }
        let place = forecast.place, calendar = place.calendar, midnight = calendar.startOfDay(for: date)
        self.date = date
        self.place = place
        self.conditions = conditions
        hours = (0...24).compactMap { step in
            let at = date.addingTimeInterval(Double(step) * 3600)
            return at > forecast.end ? nil : forecast.at(at).map { Hour(date: at, temperature: $0.temperature, rain: $0.rain) }
        }
        minutes = (0..<60).map { forecast.at(date.addingTimeInterval(Double($0) * 60))?.rain ?? 0 }
        days = Self.days(forecast, from: now)
        sun = SunTimes(on: date, place: place)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: midnight) ?? midnight.addingTimeInterval(86_400)
        let steps = Array(stride(from: midnight, through: tomorrow, by: 1200))
        sunPath = steps.map { Height(date: $0, degrees: Celestial.sun(at: $0, latitude: place.latitude, longitude: place.longitude).height) }
        moonPath = steps.map { Height(date: $0, degrees: Celestial.moon(at: $0, latitude: place.latitude, longitude: place.longitude).height) }
        moonPhase = Celestial.moonPhase(at: date)

        func burn(_ height: Double, _ at: Date) -> Double { Ultraviolet.index(sun: height, cloud: forecast.at(at)?.cloud ?? 0) }
        ultraviolet = burn(Celestial.sun(at: date, latitude: place.latitude, longitude: place.longitude).height, date)
        let through = sunPath.map { (value: burn($0.degrees, $0.date), date: $0.date) }
        strongest = through.max { $0.value < $1.value } ?? (0, date)
        let harsh = through.filter { $0.value >= Ultraviolet.harmful }
        burning = harsh.first.flatMap { first in harsh.last.map { first.date...$0.date } }
        pressureChange = (forecast.at(date.addingTimeInterval(6 * 3600))?.pressure ?? conditions.pressure) - conditions.pressure
    }

    static func == (a: Almanac, b: Almanac) -> Bool { a.date == b.date && a.place == b.place && a.conditions == b.conditions && a.days == b.days && a.hours == b.hours }

    /// Ten days from today. Each is counted in the hours that day really has, 23 or 25 of them when the clocks change.
    static func days(_ forecast: Forecast, from now: Date) -> [DaySummary] {
        let calendar = forecast.place.calendar, today = calendar.startOfDay(for: now)
        return (0..<10).compactMap { offset in
            guard let start = calendar.date(byAdding: .day, value: offset, to: today), let end = calendar.date(byAdding: .day, value: offset + 1, to: today) else { return nil }
            let hours = forecast.hours(from: start, to: end)
            guard let low = hours.map(\.conditions.temperature).min(), let high = hours.map(\.conditions.temperature).max(), hours.count >= 6 else { return nil }
            return DaySummary(date: start, low: low, high: high, chance: hours.map(\.conditions.chance).max() ?? 0, rain: hours.reduce(0) { $0 + $1.conditions.rain }, matter: matter(of: hours.map(\.conditions)))
        }
    }

    /// Two hours of rain are remembered over ten of cloud. Otherwise it is whatever there was most of.
    private static func matter(of hours: [Conditions]) -> Conditions.Matter {
        let matters = hours.map(\.matter)
        for wet in [Conditions.Matter.storm, .snow, .rain] where matters.count(where: { $0 == wet }) >= 2 { return wet }
        let dry = matters.filter { !$0.isWet }
        return Dictionary(grouping: dry, by: { $0 }).max { ($0.value.count, $0.key.rawValue) < ($1.value.count, $1.key.rawValue) }?.key ?? .cloud
    }
}

/// How strongly the sun burns.
enum Ultraviolet {
    /// From here on the World Health Organization advises covering up.
    static let harmful = 3.0

    /// The index under a clear sky depends almost only on how high the sun is; cloud then takes some of it away.
    static func index(sun height: Double, cloud: Double) -> Double {
        let up = max(sin(height * .pi / 180), 0)
        return 12.5 * pow(up, 2.42) * (1 - 0.75 * pow(cloud, 3.4))
    }
}
