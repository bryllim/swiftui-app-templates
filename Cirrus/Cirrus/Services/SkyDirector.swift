import Foundation
import SkyEngine

/// Decides what the window shows: turns a place, an instant and its weather into lights and clouds.
/// Everything here changes evenly with time, because someone may be dragging through it.
enum SkyDirector {
    static func moment(at date: Date, place: Place, conditions c: Conditions) -> SkyMoment {
        let sun = Celestial.sun(at: date, latitude: place.latitude, longitude: place.longitude)
        let moon = Celestial.moon(at: date, latitude: place.latitude, longitude: place.longitude)
        let wet = ramp(0, 0.7, c.rain), snow: Double = c.fall == .snow ? 1 : 0
        let cover = max(ramp(0.62, 0.90, c.cloud), c.fog * 0.42)
        let dark = 0.30 * ramp(0.8, 1, c.cloud) + 0.32 * wet * (1 - snow) + 0.36 * c.thunder
        return SkyMoment(sun: lamp(sun, place), moon: lamp(moon, place),
                         moonlit: Float(Celestial.moonlit(phase: Celestial.moonPhase(at: date))),
                         cover: Float(cover), haze: Float(1.1 + 1.5 * c.humidity * c.humidity), fog: Float(c.fog),
                         fall: Float(min(wet * (0.55 + c.rain * 0.08), 1)),
                         gloom: Float(dark * (1 - snow * wet) - 0.48 * snow * wet - 0.50 * c.fog * (1 - wet)), clouds: clouds(c, wet: wet, snow: snow))
    }

    /// Every kind of cloud any hour of a forecast calls for, soonest first, so they can be made ahead of time.
    static func kinds(in forecast: Forecast, from: Date) -> [CloudKind] {
        var seen: [CloudKind] = []
        for (date, hour) in forecast.hours(from: from, to: forecast.end) {
            for part in moment(at: date, place: forecast.place, conditions: hour).clouds where !seen.contains(part.kind) { seen.append(part.kind) }
        }
        return seen
    }

    /// The window looks towards the noon sun: south from the northern half of the world and north from the southern,
    /// where the sun crosses from right to left.
    private static func lamp(_ body: Bearing, _ place: Place) -> Lamp {
        let west = -cos(body.height * .pi / 180) * sin(body.azimuth * .pi / 180)
        return Lamp(across: Float(place.latitude < 0 ? -west : west), height: Float(body.height))
    }

    /// At most two clouds are ever mixed; the shares of the two strongest are scaled to fill the picture.
    private static func clouds(_ c: Conditions, wet: Double, snow: Double) -> [SkyMoment.Part] {
        let dry = 1 - wet, open = 1 - c.fog
        let a = ramp(0.20, 0.32, c.cloud), b = ramp(0.56, 0.68, c.cloud), d = ramp(0.82, 0.92, c.cloud)
        let storm = wet * c.thunder
        let shares: [(CloudKind, Double)] = [
            (.wisps, (1 - a) * dry * open), (.fair, a * (1 - b) * dry * open), (.broken, b * (1 - d) * dry * open), (.overcast, d * dry * open),
            (.fog, dry * c.fog), (.storm, storm), (.snow, (wet - storm) * snow), (.rain, (wet - storm) * (1 - snow))
        ]
        let top = shares.filter { $0.1 > 0.01 }.sorted { $0.1 > $1.1 }.prefix(2)
        let whole = top.reduce(0) { $0 + $1.1 }
        // Kept in one fixed order, so the cloud in front does not swap places halfway through a change.
        return CloudKind.allCases.compactMap { kind in top.first { $0.0 == kind }.map { SkyMoment.Part(kind: kind, amount: Float($0.1 / whole)) } }
    }

    private static func ramp(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(max((x - a) / (b - a), 0), 1)
        return t * t * (3 - 2 * t)
    }
}
