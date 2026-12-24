import simd

/// The room the instrument is photographed in. Metal shows nothing but its surroundings, so this is where
/// its looks come from: one large lamp up and to the left, one thin strip low on the right, and a floor
/// darker than the ceiling.
struct Studio {
    let isBare: Bool

    /// The lamp that casts shadows.
    static let key = simd_normalize(V3(-0.5, 0.66, 0.62))
    /// The strip, for the thinner streak it draws.
    static let strip = simd_normalize(V3(0.9, -0.12, 0.42))
    private static let keyRight = simd_normalize(simd_cross(V3(0, 1, 0), key))
    private static let keyUp = simd_cross(key, keyRight)

    /// Light from the big lamp arriving from direction `d`. Its edges are crisp enough to see in a polished bevel.
    @inline(__always) func lamp(_ d: V3) -> Float {
        let facing = simd_dot(d, Self.key)
        guard facing > 0.12 else { return 0 }
        let x = simd_dot(d, Self.keyRight) / facing, y = simd_dot(d, Self.keyUp) / facing
        let box = rise(0.9, 0.5, abs(x)) * rise(0.56, 0.24, abs(y))
        // Brighter towards its top, as a lamp behind cloth is.
        return box * (isBare ? 2.5 : 5.2) * (0.8 + 0.7 * y)
    }

    /// Everything else: the strip, a light behind, the ceiling and the floor.
    @inline(__always) func room(_ d: V3) -> V3 {
        let height = d.y * 0.5 + 0.5
        let strip = rise(0.2, 0.08, abs(d.x * 0.32 - d.z * 0.95 + 0.02)) * rise(0.2, 0.55, d.x) * rise(0.85, 0.4, abs(d.y + 0.1))
        let back = rise(0.25, 0.75, -d.z) * rise(-0.3, 0.6, d.y)
        if isBare {
            // A white cove with black cards either side. Without the cards bright metal on white has no edges.
            let card = rise(0.62, 0.86, abs(d.x + 0.1)) * rise(-0.5, 0.3, d.z + 0.25) + rise(-0.15, -0.6, d.y) * 0.8
            let cove = mix(0.42, 1.02, height * height * (3 - 2 * height))
            let level = mix(cove, 0.1, clamp01(card) * 0.86) + strip * 0.9 + back * 0.25
            return V3(0.985, 0.995, 1.01) * level
        }
        let cove = mix(0.012, 0.15, height * height)
        return V3(0.95, 0.975, 1.02) * cove + V3(0.93, 0.97, 1.03) * (strip * 2.1 + back * 0.55)
    }
}

/// How a finish answers light.
struct Metal {
    /// What a turned face reflects, and what it gives back evenly in every direction.
    var tint: V3
    var dull: V3
    /// The cut corners. On the dark finish they are cut after the dye, through to bright metal.
    var cutEdge: V3
    /// The strength of the streaks a lamp draws across the turning marks.
    var fan: V3
    var ambient: Float
    /// Clear film over the dye, which reflects at glancing angles whatever the colour under it.
    var film: Float
    /// The faint rings a lathe leaves, as a share of the light.
    var turning: Float
    /// What is left of the light on a face where the lamp's band does not reach.
    var shade: Float
    /// The brightest the lamp can make a face.
    var most: Float
    /// How much light reaches the inside wall of a ring.
    var inside: Float
    /// How much the walls of a cut line catch or lose.
    var cut: Float

    init(_ finish: Finish) {
        switch finish {
        case .graphite:
            tint = V3(0.042, 0.043, 0.046); dull = V3(0.013, 0.0133, 0.0145); cutEdge = V3(0.5, 0.505, 0.515)
            fan = V3(0.3, 0.3, 0.305); ambient = 0.6; film = 0.4; turning = 0.13
            shade = 0.26; most = 0.24; inside = 0.7; cut = 0.8
        case .bare:
            tint = V3(0.42, 0.426, 0.435); dull = V3(0.075, 0.075, 0.077); cutEdge = V3(0.86, 0.868, 0.88)
            fan = V3(0.62, 0.62, 0.62); ambient = 1.0; film = 0.1; turning = 0.06
            shade = 0.4; most = 1.2; inside = 0.4; cut = 0.45
        }
    }

    /// What cut lines are filled with: bright on a dark face and dark on a bright one, so they can always be read.
    static let light = V3(0.74, 0.745, 0.75), ink = V3(0.011, 0.011, 0.013)

    /// The filling that stands out from a face this bright. The two are as strong as each other at the change.
    @inline(__always) static func filling(on face: V3) -> V3 { simd_dot(face, V3(0.21, 0.72, 0.07)) > 0.165 ? ink : light }

    /// The accent: the yellow of the signs on an airfield, as painted and as it glows. Both allow for the way
    /// film holds back strong colours.
    static let signal = V3(2.6, 0.62, 0.006)
    static let signalGlow = V3(1.0, 0.42, 0.015)
}
