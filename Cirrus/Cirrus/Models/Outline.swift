import Foundation

/// The one sentence under the temperature: what matters next, and when it changes.
struct Outline {
    typealias Matter = Conditions.Matter

    /// One stretch of the same sort of weather.
    struct Spell: Equatable {
        var matter: Matter
        var start: Date
        /// When something else begins, or nil if it lasts as far as the sentence looks.
        var end: Date?
    }

    let forecast: Forecast
    var wording: Wording

    /// How far ahead one sentence looks.
    static let reach: TimeInterval = 14 * 3600

    /// Stretches from a moment on. A break or shower under an hour inside something longer is not worth a mention.
    func spells(from date: Date) -> [Spell] {
        // Counted from the half hour, so that the same shower ends at the same time whenever it is asked about.
        let step: TimeInterval = 1800, count = Int(Self.reach / step)
        let date = Date(timeIntervalSince1970: (date.timeIntervalSince1970 / step).rounded(.down) * step)
        var kinds = (0...count).compactMap { forecast.at(date.addingTimeInterval(Double($0) * step)).map(\.matter) }
        guard kinds.count > 2 else { return [] }
        for i in 1..<kinds.count - 1 where kinds[i] != kinds[i - 1] && kinds[i + 1] == kinds[i - 1] { kinds[i] = kinds[i - 1] }
        var spells: [Spell] = []
        for (i, kind) in kinds.enumerated() where spells.last?.matter != kind {
            let start = date.addingTimeInterval(Double(i) * step)
            if let last = spells.indices.last { spells[last].end = start }
            spells.append(Spell(matter: kind, start: start))
        }
        return spells
    }

    func sentence(at date: Date) -> String {
        let spells = spells(from: date)
        guard let now = spells.first else { return "No forecast for this hour" }
        let isWetNow = now.matter.isWet
        func hour(_ change: Date) -> String { wording.hour(change, from: date) }
        // What falls from the sky matters more than anything the cloud does.
        if isWetNow {
            let dry = spells.first { !$0.matter.isWet }
            let worst = spells.prefix { $0.matter.isWet }.contains { $0.matter == .storm } ? Matter.storm : now.matter
            guard let dry else { return "\(name(worst)) \(stretch(date))" }
            if let again = spells.first(where: { $0.start > dry.start && $0.matter.isWet }) {
                return "\(name(worst)) until about \(hour(dry.start)), and again from \(wording.hour(again.start, from: date, after: dry.start))"
            }
            return "\(name(worst)) until about \(hour(dry.start))"
        }
        if let wet = spells.first(where: { $0.matter.isWet }) {
            let run = spells.drop { $0.start < wet.start }.prefix { $0.matter.isWet }
            let kind = run.contains { $0.matter == .storm } ? Matter.storm : wet.matter
            let start = "\(name(kind)) from about \(hour(wet.start))"
            return run.last?.end.map { "\(start), easing by \(wording.hour($0, from: date, after: wet.start))" } ?? start
        }
        // A little more or less cloud is not news. Only a sky that will look different is.
        guard let next = spells.first(where: { Self.isNews(now.matter, $0.matter) }) else { return "\(Self.steady(now.matter)) \(stretch(date))" }
        let change = hour(next.start)
        return switch (now.matter, next.matter) {
        case (.fog, _): "Fog until about \(change)"
        case (_, .fog): "Dry, with fog from about \(change)"
        case (.clear, _): "Clear until about \(change), then cloud"
        case (.some, _): "Some cloud, closing in by about \(change)"
        case (.broken, _): "Broken cloud, clearing by about \(change)"
        default: "Grey, clearing by about \(change)"
        }
    }

    private static func isNews(_ now: Matter, _ next: Matter) -> Bool {
        let ladder: [Matter] = [.clear, .some, .broken, .cloud]
        guard let a = ladder.firstIndex(of: now), let b = ladder.firstIndex(of: next) else { return now != next }
        return abs(a - b) > 1
    }

    private func name(_ matter: Matter) -> String {
        switch matter {
        case .storm: "Thunder and rain"
        case .snow: "Snow"
        default: "Rain"
        }
    }

    private static func steady(_ matter: Matter) -> String {
        switch matter {
        case .fog: "Fog"
        case .cloud: "Grey but dry"
        case .broken: "Broken cloud, dry"
        case .some: "Some cloud, dry"
        default: "Clear and dry"
        }
    }

    /// "all day", "all evening" or "all night", whichever the moment is in.
    private func stretch(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = wording.zone
        return switch calendar.component(.hour, from: date) {
        case 5..<17: "all day"
        case 17..<21: "all evening"
        default: "all night"
        }
    }
}
