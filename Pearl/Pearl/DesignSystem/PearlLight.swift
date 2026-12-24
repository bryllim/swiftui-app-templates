import SwiftUI

/// How the room lights the pearl. Every value animates, so a change of state is the light moving,
/// never one picture swapped for another.
struct PearlLight: Hashable, Sendable {
    /// Where the key light stands, seen from the pearl: right, down, and towards the viewer.
    /// It need not be a unit vector. A negative `z` puts the light behind the pearl.
    var x: Double
    var y: Double
    var z: Double
    /// Strength of the key light.
    var key: Double
    /// Light with no direction, which keeps the dark side from closing up.
    var fill = 0.05
    /// How strongly the surface splits light into rose, blue and green.
    var film = 1.0
    /// A thin light from behind.
    var rim = 0.0
    /// 0 is white light, 1 is the red of money past its limit.
    var alarm = 0.0

    var direction: SIMD3<Double> {
        let vector = SIMD3(x, y, z)
        let length = (vector * vector).sum().squareRoot()
        return length > 0.0001 ? vector / length : SIMD3(0, 0, 1)
    }

    /// The same room with the light carried towards a finger. `offset` runs from -1 to 1 across the pearl.
    func following(_ offset: CGSize, strength: Double) -> PearlLight {
        var light = self
        let reach = 1.25
        light.x += (offset.width * reach - light.x) * strength
        light.y += (offset.height * reach - light.y) * strength
        light.z += (0.75 - light.z) * strength
        light.key += (max(key, 0.9) - light.key) * strength
        light.film += (1.15 - light.film) * strength
        return light
    }
}

extension PearlLight: Animatable {
    struct Vector: VectorArithmetic {
        var values = SIMD8<Double>.zero

        static let zero = Vector()
        static func + (lhs: Vector, rhs: Vector) -> Vector { Vector(values: lhs.values + rhs.values) }
        static func - (lhs: Vector, rhs: Vector) -> Vector { Vector(values: lhs.values - rhs.values) }
        mutating func scale(by factor: Double) { values *= factor }
        var magnitudeSquared: Double { (values * values).sum() }
    }

    var animatableData: Vector {
        get { Vector(values: [x, y, z, key, fill, film, rim, alarm]) }
        set {
            let new = newValue.values
            (x, y, z, key) = (new[0], new[1], new[2], new[3])
            (fill, film, rim, alarm) = (new[4], new[5], new[6], new[7])
        }
    }
}

/// What the pearl has to say, said with light alone.
enum PearlMood: String, CaseIterable, Sendable {
    /// On or ahead of plan: lit high and full.
    case bright
    /// A little behind: the light has moved round to the side.
    case even
    /// Not much left: a crescent.
    case low
    /// Past the limit: eclipsed, with a red edge.
    case over
    /// Nothing here yet: barely lit, waiting.
    case waiting
    /// Something could not be read: flat light from below, no colour.
    case lost
    /// A goal reached: lit from everywhere it can be.
    case whole

    var light: PearlLight {
        switch self {
        case .bright: PearlLight(x: -0.42, y: -0.78, z: 0.62, key: 1.0, fill: 0.02, film: 1, rim: 0.1)
        case .even: PearlLight(x: -0.86, y: -0.5, z: 0.24, key: 0.95, fill: 0.012, film: 1, rim: 0.08)
        case .low: PearlLight(x: -0.72, y: -0.66, z: -0.66, key: 1.0, fill: 0.008, film: 0.9, rim: 0.05)
        case .over: PearlLight(x: 0.1, y: -0.82, z: -0.72, key: 0.05, fill: 0.005, film: 0.1, rim: 0.9, alarm: 1)
        case .waiting: PearlLight(x: -0.06, y: -1, z: -0.62, key: 1.0, fill: 0.004, film: 0.22, rim: 0.05)
        case .lost: PearlLight(x: 0.3, y: 0.9, z: 0.1, key: 0.3, fill: 0.075, film: 0, rim: 0)
        case .whole: PearlLight(x: -0.2, y: -0.62, z: 0.9, key: 1.15, fill: 0.06, film: 1.25, rim: 0.3)
        }
    }

    /// Read out where the pearl is information.
    var spokenDescription: String {
        switch self {
        case .bright: "Pearl, fully lit. On plan."
        case .even: "Pearl, lit from the side. A little behind plan."
        case .low: "Pearl, a thin crescent. Not much left."
        case .over: "Pearl, dark with a red edge. Over budget."
        case .waiting: "Pearl, unlit. Nothing here yet."
        case .lost: "Pearl, dimly lit from below. Something went wrong."
        case .whole: "Pearl, brightly lit. Finished."
        }
    }
}
