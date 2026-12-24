import simd

/// The kinds of cloud the app can make. Raw values name files in the cache.
public enum CloudKind: String, CaseIterable, Sendable, Codable {
    case wisps, fair, broken, overcast, rain, storm, snow, fog
}

/// One soft ball in the skeleton of a cloud.
struct Puff {
    var centre: SIMD3<Float>
    var radius: Float
}

/// What a cloud is built from, before noise gives it a surface.
struct CloudForm {
    var puffs: [Puff] = []
    /// Height of the flat base, and how softly it is cut.
    var base: Float = -0.36
    var baseSoft: Float = 0.045
    /// Height of each generation of bumps, as a distance the surface is pushed out.
    var bumps: SIMD4<Float> = [0.13, 0.110, 0.062, 0.028]
    var bumpScale: Float = 3.1
    /// Depth over which the surface goes from air to cloud: low is crisp, high is mist.
    var edge: Float = 0.027
    var edgeBelow: Float = 0.10
    var density: Float = 105
    /// How far slow noise bends the whole thing.
    var bend: Float = 0.10
    /// Share of the surface that is misty instead of crisp.
    var mist: Float = 0.5
    /// Torn, uneven thickness, 0 for a solid body.
    var torn: Float = 0
    var stretch = SIMD3<Float>(1, 1, 1)
    var seed: UInt32 = 1
    /// Places inside where lightning glows, and how strongly.
    var sparks: [SIMD4<Float>] = []

    static func make(_ kind: CloudKind) -> CloudForm {
        switch kind {
        case .fair: cumulus(seed: 4, width: 1.0, height: 0.66)
        case .broken: broken()
        case .overcast: deck(seed: 23, density: 46, tall: 0.30)
        case .rain: rain()
        case .storm: storm()
        case .snow: snow()
        case .wisps: wisps()
        case .fog: fog()
        }
    }

    /// A heap cloud: heads of many sizes piled on one flat base, tall off centre and trailing away at both ends.
    static func cumulus(seed: UInt64, width: Float, height: Float, heads: Int = 26) -> CloudForm {
        var form = CloudForm(), dice = Dice(seed)
        form.seed = UInt32(truncatingIfNeeded: seed &* 7 &+ 3)
        for i in 0..<heads {
            let u = (Float(i) + dice.roll()) / Float(heads) * 2 - 1
            // The outline: one main swell left of centre, a lesser one to the right, and low ends.
            let swell = exp(-pow((u + 0.18) / 0.34, 2)) + 0.58 * exp(-pow((u - 0.44) / 0.20, 2)) + 0.14 * (1 - u * u)
            let rise = min(swell, 1.05) * dice.roll(0.45, 1.08)
            let r = 0.05 + 0.13 * min(swell, 1) * dice.roll(0.55, 1.1)
            let depth = dice.roll(-1, 1)
            let x = u * width, z = depth * (0.10 + 0.28 * min(swell, 1))
            // Heads at the front stand lower, so they are seen against the ones behind.
            let top = form.base + max(r * 0.8, rise * height * (1 - 0.45 * max(depth, 0)))
            var y = form.base + r * 0.6
            while y < top - r * 0.4 {
                form.puffs.append(Puff(centre: [x + dice.roll(-0.04, 0.04), y, z * 0.9], radius: r * dice.roll(0.9, 1.15)))
                y += r * 0.8
            }
            let crown = SIMD3(x, top, z)
            form.puffs.append(Puff(centre: crown, radius: r))
            for _ in 0..<4 {
                let a = dice.roll(0, 2 * .pi), up = dice.roll(-0.2, 0.95)
                let s = sqrt(1 - up * up)
                form.puffs.append(Puff(centre: crown + SIMD3(cos(a) * s, up, sin(a) * s) * r * 0.9, radius: r * dice.roll(0.35, 0.62)))
            }
        }
        return form
    }

    static func broken() -> CloudForm {
        var form = cumulus(seed: 16, width: 1.12, height: 0.60)
        form.density = 90
        return form
    }

    /// A layer that runs off both sides of the screen, lumpy above and flat below.
    static func deck(seed: UInt64, density: Float, tall: Float) -> CloudForm {
        var form = CloudForm(), dice = Dice(seed)
        form.seed = UInt32(truncatingIfNeeded: seed &* 5 &+ 1)
        form.density = density
        form.base = -0.30
        form.baseSoft = 0.10
        form.edge = 0.07
        form.edgeBelow = 0.16
        form.bend = 0.16
        form.bumps = [0.15, 0.08, 0.036, 0.016]
        for i in 0..<30 {
            let u = Float(i) / 29 * 2 - 1
            let r = dice.roll(0.18, 0.28)
            form.puffs.append(Puff(centre: [u * 1.75, form.base + r * 0.7 + dice.roll(0, tall), dice.roll(-0.35, 0.35)], radius: r))
        }
        return form
    }

    static func rain() -> CloudForm {
        var form = deck(seed: 41, density: 70, tall: 0.42)
        form.base = -0.22
        form.edgeBelow = 0.20
        form.baseSoft = 0.14
        return form
    }

    /// A tower that has grown until it spreads against the ceiling of the weather.
    static func storm() -> CloudForm {
        var form = cumulus(seed: 3, width: 0.86, height: 0.78), dice = Dice(91)
        form.density = 78
        form.edge = 0.03
        for i in 0..<16 {
            let u = Float(i) / 15 * 2 - 1
            form.puffs.append(Puff(centre: [u * 1.35, form.base + 0.13 + dice.roll(0, 0.10), dice.roll(-0.30, 0.12)], radius: dice.roll(0.13, 0.20)))
        }
        form.sparks = [[-0.12, 0.08, -0.12, 1.5], [0.36, -0.06, -0.05, 0.8], [-0.62, -0.20, 0.0, 0.5]]
        return form
    }

    static func snow() -> CloudForm {
        var form = deck(seed: 73, density: 24, tall: 0.34)
        form.edge = 0.16
        form.edgeBelow = 0.30
        form.bumps = [0.16, 0.07, 0.025, 0.010]
        form.baseSoft = 0.2
        return form
    }

    /// Ice combed out by high wind: thin, long and mostly air.
    static func wisps() -> CloudForm {
        var form = CloudForm(), dice = Dice(5)
        form.seed = 88
        form.base = -9
        form.density = 5.5
        form.edge = 0.42
        form.edgeBelow = 0.42
        form.bend = 0.16
        form.torn = 1
        form.stretch = [0.55, 1, 1]
        form.bumps = [0.05, 0.04, 0.02, 0.01]
        for i in 0..<9 {
            let u = Float(i) / 8 * 2 - 1
            form.puffs.append(Puff(centre: [u * 1.15, u * 0.20 - u * u * 0.10 + dice.roll(-0.10, 0.10), dice.roll(-0.2, 0.2)], radius: dice.roll(0.16, 0.28)))
        }
        return form
    }

    static func fog() -> CloudForm {
        var form = deck(seed: 97, density: 15, tall: 0.10)
        form.base = -9
        form.edge = 0.38
        form.edgeBelow = 0.38
        form.bend = 0.2
        form.torn = 0.55
        form.stretch = [0.45, 1.1, 1]
        form.bumps = [0.10, 0.05, 0.02, 0.01]
        return form
    }

    /// Distance to the skeleton, negative inside. Neighbouring balls melt together.
    @inline(__always)
    func skeleton(_ p: SIMD3<Float>) -> Float {
        let k: Float = 26
        var sum: Float = 0
        for puff in puffs {
            let d = simd_distance(p, puff.centre) - puff.radius
            if d < 0.6 { sum += exp(-k * d) }
        }
        return sum > 0 ? -log(sum) / k : 0.6
    }
}
