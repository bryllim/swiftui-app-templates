import Foundation

/// What each drawing on the detail page means, in one sentence. The sentence stands over the drawing, so it always
/// names its subject.
struct Remarks: Sendable, Equatable {
    var units: Units
    var wording: Wording

    // MARK: Numbers

    func degrees(_ celsius: Double) -> String { Self.degrees(units.temperature.degrees(celsius)) }
    static func degrees(_ value: Int) -> String { value < 0 ? "\u{2212}\(-value)°" : "\(value)°" }

    func wind(_ metresPerSecond: Double) -> String { "\(Int(units.wind.value(metresPerSecond).rounded()))\u{A0}\(units.wind.symbol)" }

    func pressure(_ hectopascals: Double) -> String {
        let value = units.pressure.value(hectopascals)
        return units.pressure == .hectopascals ? "\(Int(value.rounded()))\u{A0}hPa" : "\(value.formatted(.number.precision(.fractionLength(2)).locale(wording.locale)))\u{A0}inHg"
    }

    func rain(_ millimetres: Double) -> String {
        let places = units.rain == .inches ? 2 : millimetres < 9.95 ? 1 : 0
        return "\(units.rain.value(millimetres).formatted(.number.precision(.fractionLength(places)).locale(wording.locale)))\u{A0}\(units.rain.symbol)"
    }

    /// Distances go with the wind: whoever thinks in miles an hour thinks in miles.
    func distance(_ kilometres: Double) -> String {
        let isMiles = units.wind == .milesPerHour, value = isMiles ? kilometres / 1.609344 : kilometres
        let text = value < 3 ? value.formatted(.number.precision(.fractionLength(1)).locale(wording.locale)) : "\(Int(value.rounded()))"
        return "\(text)\u{A0}\(isMiles ? "miles" : "km")"
    }

    /// To the nearest five, and never certain.
    static func chance(_ share: Double) -> String { percent(min((share * 20).rounded() / 20, 0.95)) }
    static func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }

    // MARK: Sentences

    func hours(_ a: Almanac) -> String {
        guard let warm = a.hours.max(by: { $0.temperature < $1.temperature }), let cold = a.hours.min(by: { $0.temperature < $1.temperature }), let first = a.hours.first else { return "No hours left in this forecast" }
        let feels = units.temperature.degrees(a.conditions.feelsLike), real = units.temperature.degrees(first.temperature)
        let turn: String
        if warm.temperature - cold.temperature < 2.5 {
            turn = "Close to \(degrees(first.temperature)) for the next day"
        } else if warm.temperature - first.temperature > 1 {
            turn = "Up to \(degrees(warm.temperature)) at about \(wording.hour(warm.date, from: a.date))"
        } else {
            turn = "Down to \(degrees(cold.temperature)) by about \(wording.hour(cold.date, from: a.date))"
        }
        return abs(feels - real) >= 3 ? "\(turn). It feels like \(Self.degrees(feels))" : turn
    }

    func minutes(_ a: Almanac) -> String {
        let what = a.conditions.fall == .snow || a.conditions.temperature < 1 ? "snow" : "rain", wet = a.minutes.map { $0 > 0.1 }
        guard let first = wet.firstIndex(of: true) else { return "No \(what) in the next hour" }
        if first > 0 { return "\(what.capitalized) starts in about \(Self.minutes(first))" }
        if let end = wet.firstIndex(of: false) { return "\(what.capitalized) stops in about \(Self.minutes(end))" }
        let start = a.minutes.prefix(10).reduce(0, +) / 10, finish = a.minutes.suffix(10).reduce(0, +) / 10
        return finish > start * 1.35 ? "\(what.capitalized) for the next hour, getting heavier" : finish < start * 0.7 ? "\(what.capitalized) for the next hour, getting lighter" : "Steady \(what) for the next hour"
    }

    private static func minutes(_ count: Int) -> String {
        let rounded = count < 10 ? count : Int((Double(count) / 5).rounded()) * 5
        return rounded == 1 ? "a minute" : "\(rounded) minutes"
    }

    func days(_ a: Almanac) -> String {
        let today = wording.startOfDay(a.days.first?.date ?? a.date), wet = a.days.filter { $0.matter.isWet }
        func name(_ day: DaySummary) -> String { day.date == today ? "today" : wording.weekday(day.date) }
        guard let first = a.days.first, let warm = a.days.max(by: { $0.high < $1.high }) else { return "No days left in this forecast" }
        if wet.isEmpty { return "Dry for the next \(a.days.count) days, warmest on \(name(warm))".replacingOccurrences(of: "on today", with: "today") }
        if wet.count == a.days.count { return "Wet every day for the next \(a.days.count) days" }
        if wet.count == 1, let only = wet.first { return "One wet day, \(name(only)), in the next \(a.days.count)" }
        if !first.matter.isWet, let dry = a.days.firstIndex(where: { $0.matter.isWet }), dry > 1 { return "Dry until \(name(a.days[dry])), and \(wet.count) wet days in \(a.days.count)" }
        return "\(wet.count) wet days in the next \(a.days.count), warmest \(warm.date == today ? "today" : "on \(name(warm))")"
    }

    func wind(_ a: Almanac) -> String {
        let strength = Self.beaufort(a.conditions.wind)
        return a.conditions.wind < 0.5 ? "Hardly any wind" : "\(strength) from the \(Self.compass(a.conditions.windFrom)), \(wind(a.conditions.wind))"
    }

    /// Words of the Beaufort scale, shortened.
    static func beaufort(_ metresPerSecond: Double) -> String {
        switch metresPerSecond {
        case ..<0.5: "Calm"
        case ..<3.4: "Light wind"
        case ..<8: "A breeze"
        case ..<13.9: "Strong wind"
        case ..<20.8: "A gale"
        default: "A storm wind"
        }
    }

    static func compass(_ degrees: Double) -> String {
        let names = ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
        return names[Int((degrees / 45).rounded()) % 8]
    }

    func sun(_ a: Almanac) -> String {
        switch (a.sun.rise, a.sun.set) {
        case (nil, nil): return a.sun.daylight > 0 ? "The sun does not set" : "The sun does not rise"
        case (let rise?, let set):
            // In high summer in the north the sun can set just after midnight and be up again before dawn elsewhere.
            if let set, set < rise, a.date < set { return "Sunset at \(wording.clock(set)), in \(Wording.length(set.timeIntervalSince(a.date)))" }
            if a.date < rise { return "Sunrise at \(wording.clock(rise)), then \(Wording.length(a.sun.daylight)) of daylight" }
            if let set, a.date < set { return "Sunset at \(wording.clock(set)), in \(Wording.length(set.timeIntervalSince(a.date)))" }
            return set.map { "The sun set at \(wording.clock($0)), after \(Wording.length(a.sun.daylight)) of daylight" } ?? "The sun is up until tomorrow"
        case (nil, let set?): return a.date < set ? "Sunset at \(wording.clock(set))" : "The sun set at \(wording.clock(set))"
        }
    }

    static func moon(_ phase: Double) -> String {
        let lit = percent(Celestial.moonlit(phase: phase))
        return switch phase {
        case ..<0.02, 0.98...: "New moon"
        case ..<0.23: "A young moon, \(lit) lit"
        case ..<0.27: "First quarter moon"
        case ..<0.48: "A growing moon, \(lit) lit"
        case ..<0.52: "Full moon"
        case ..<0.73: "A shrinking moon, \(lit) lit"
        case ..<0.77: "Last quarter moon"
        default: "An old moon, \(lit) lit"
        }
    }

    func ultraviolet(_ a: Almanac) -> String {
        guard let burning = a.burning else { return "UV stays low, so no need to cover up" }
        if a.date > burning.upperBound { return "UV is low for the rest of the day" }
        let end = wording.hour(burning.upperBound)
        return a.date < burning.lowerBound ? "Cover up from about \(wording.hour(burning.lowerBound)) to \(end), when UV reaches \(Int(a.strongest.value.rounded()))"
            : "UV is \(Int(a.ultraviolet.rounded())) now, so cover up until about \(end)"
    }

    func humidity(_ a: Almanac) -> String {
        switch a.conditions.humidity {
        case ..<0.35: "Dry air"
        case ..<0.65: "Comfortable air"
        case ..<0.85: a.conditions.temperature > 22 ? "Humid, so it feels warmer" : "Damp air"
        default: a.conditions.temperature > 22 ? "Very humid and close" : "Very damp air"
        }
    }

    func pressure(_ a: Almanac) -> String {
        a.pressureChange > 1.5 ? "Pressure is rising, so the weather should settle" : a.pressureChange < -1.5 ? "Pressure is falling, so expect a change" : "Pressure is steady"
    }

    func visibility(_ a: Almanac) -> String {
        switch a.conditions.visibility {
        case ..<1: "Thick fog hides most things"
        case ..<4: "Mist hides the distance"
        case ..<12: "Hazy in the distance"
        default: "A clear view to the horizon"
        }
    }
}
