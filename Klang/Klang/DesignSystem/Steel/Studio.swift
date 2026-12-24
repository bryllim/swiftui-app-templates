import SwiftUI

/// A direction, in the space of the screen: x to the right, y down, z towards the viewer.
struct Direction: Equatable, Sendable {
    var x: Double, y: Double, z: Double

    init(_ x: Double, _ y: Double, _ z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    var unit: Direction {
        let length = max((x * x + y * y + z * z).squareRoot(), 1e-9)
        return Direction(x / length, y / length, z / length)
    }

    func dot(_ other: Direction) -> Double { x * other.x + y * other.y + z * other.z }
}

/// The room the steel sits in: one large softbox, a strip light opposite, a little sky and a dark floor.
///
/// Metal has no colour of its own, it only shows what is around it. So nothing here paints a highlight. Every
/// surface works out which part of this room it reflects, and because they all look at the same room, their
/// highlights line up and move together.
struct Studio: Equatable, Sendable {
    /// Where the softbox hangs, as an offset from the viewer. (-0.5, -0.8) is above the left shoulder.
    var lightX = -0.5
    var lightY = -0.8
    /// 1 is the full exposure of the scheme. Lower dims every light, not the metal.
    var power = 1.0
    /// Aluminium in a white room, rather than steel in a dark one.
    var isBright = false

    /// How the metal was cut, which decides how far a highlight smears across the grain.
    enum Finish: Sendable {
        case polished, satin, turned

        var spread: Double {
            switch self {
            case .polished: 0.05
            case .satin: 0.16
            case .turned: 0.5
            }
        }
    }

    /// Brightness of a surface facing `normal`. A cut runs around the axis, so its grooves tip the normal along
    /// `across`, and a turned face shows the average of everything those grooves can see: the bow tie of light
    /// on the back of a watch.
    func brightness(normal: Direction, across: Direction, finish: Finish) -> Double {
        let spread = finish.spread
        var total = 0.0, weight = 0.0
        for step in -4...4 {
            let share = Double(step) / 4
            let bend = share * spread * 1.6
            let amount = exp(-share * share * 2.6)
            let tipped = Direction(normal.x + across.x * bend, normal.y + across.y * bend, normal.z + across.z * bend).unit
            total += room(reflecting: tipped, blur: spread) * amount
            weight += amount
        }
        return total / weight * power
    }

    /// What a mirror with this normal shows someone looking straight at the screen.
    /// A rougher cut sees each light with softer edges, and dimmer, since the same light is spread further.
    private func room(reflecting normal: Direction, blur: Double) -> Double {
        let twice = 2 * normal.z
        let ray = Direction(twice * normal.x, twice * normal.y, twice * normal.z - 1)
        let key = Direction(lightX, lightY, 0.26).unit
        let strip = Direction(-lightX * 1.2 + 0.2, -lightY * 0.55, 0.06).unit
        let overhead = Self.step(-0.3, 1, -ray.y)
        let soft = blur * 0.3
        if isBright {
            return 0.49 + 0.16 * overhead + 1.1 * Self.step(0.8 - soft, 0.985, ray.dot(key))
                + 0.7 * Self.step(0.86 - soft, 0.99, ray.dot(strip)) - 0.26 * Self.step(0.3, 1, ray.y)
        }
        let spread = 1 - blur * 0.45
        return 0.022 + 0.05 * overhead + 3.0 * spread * Self.step(0.83 - soft, 0.99, ray.dot(key))
            + 0.95 * spread * Self.step(0.89 - soft, 0.992, ray.dot(strip))
    }

    private static func step(_ low: Double, _ high: Double, _ value: Double) -> Double {
        let share = min(max((value - low) / (high - low), 0), 1)
        return share * share * (3 - 2 * share)
    }

    /// Light to colour: a soft shoulder instead of clipping, and the faint blue of bare steel in the mid tones.
    func color(_ light: Double, albedo: Double = 1) -> Color {
        // White paint and aluminium lose less to shadow than blackened steel does.
        let albedo = isBright ? 0.45 + albedo * 0.55 : albedo
        let exposed = isBright ? min(light, 1) : 1 - exp(-light * 1.6)
        let tone = pow(max(exposed * albedo, 0), 1 / 2.2)
        let cool = (1 - tone) * (isBright ? 0.035 : 0.05)
        return Color(.sRGB, red: tone * (1 - cool), green: tone * (1 - cool * 0.45), blue: tone)
    }
}
