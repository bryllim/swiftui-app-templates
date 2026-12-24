import Foundation
import simd

/// Air lit by a sun, after Hillaire's 2020 production sky model: Rayleigh and Mie scattering, ozone, and light
/// that has bounced more than once. Ozone is what keeps the hour after sunset blue instead of green.
/// Distances are kilometres and the sun's light is one unit in every channel.
final class Atmosphere: Sendable {
    static let ground: Float = 6360
    static let top: Float = 6460
    static let rayleigh = SIMD3<Float>(7.1, 13.558, 32.5) * 1e-3
    /// Red is taken near 620 nm, where screens show it and where ozone absorbs most. The usual figures use 680 nm
    /// and turn dusk purple.
    static let ozone = SIMD3<Float>(1.70, 1.72, 0.085) * 1e-3
    static let mieScatter: Float = 3.996e-3
    static let mieExtinct: Float = 8.4e-3
    static let shared = Atmosphere()

    private static let columns = 128, rows = 48
    private static let bounceSize = 20
    private let clear: [SIMD3<Float>]
    private let bounce: [SIMD3<Float>]

    private init() {
        var clear = [SIMD3<Float>](repeating: .zero, count: Self.columns * Self.rows)
        for row in 0..<Self.rows {
            let height = Self.height(row)
            for column in 0..<Self.columns {
                clear[row * Self.columns + column] = Self.march(height, Self.cosine(column))
            }
        }
        self.clear = clear
        var bounce = [SIMD3<Float>](repeating: .zero, count: Self.bounceSize * Self.bounceSize)
        for row in 0..<Self.bounceSize {
            for column in 0..<Self.bounceSize {
                let h = Float(row) / Float(Self.bounceSize - 1) * 99 + 0.05
                let c = Float(column) / Float(Self.bounceSize - 1) * 2 - 1
                bounce[row * Self.bounceSize + column] = Self.bounced(h, c, clear)
            }
        }
        self.bounce = bounce
    }

    // MARK: Tables

    private static func height(_ row: Int) -> Float {
        let v = Float(row) / Float(rows - 1)
        return v * v * 99.9 + 0.01
    }

    /// Columns crowd towards the horizon, where the light changes fastest.
    private static func cosine(_ column: Int) -> Float {
        let v = Float(column) / Float(columns - 1) * 2 - 1
        return v * v * v * 0.8 + v * 0.2
    }

    private static func column(_ cosine: Float) -> Float {
        // Newton's method for the inverse of `cosine`; four steps are plenty for a table lookup.
        var v = cosine < 0 ? -pow(-cosine, 0.55) : pow(cosine, 0.55)
        for _ in 0..<4 { v -= (v * v * v * 0.8 + v * 0.2 - cosine) / (v * v * 2.4 + 0.2) }
        return (min(max(v, -1), 1) + 1) / 2 * Float(columns - 1)
    }

    static func air(_ h: Float) -> (rayleigh: Float, mie: Float, ozone: Float) {
        (exp(-h / 8), exp(-h / 1.2), max(0, 1 - abs(h - 25) / 15))
    }

    private static func extinction(_ h: Float) -> SIMD3<Float> {
        let a = air(max(h, 0))
        return rayleigh * a.rayleigh + SIMD3(repeating: mieExtinct * a.mie) + ozone * a.ozone
    }

    /// How far a ray runs before it leaves the air, or nil when the ground stops it.
    private static func toTop(_ r: Float, _ c: Float) -> Float? {
        if c < 0, r * r * (c * c - 1) + ground * ground >= 0 { return nil }
        return -r * c + sqrt(max(0, r * r * (c * c - 1) + top * top))
    }

    private static func toGround(_ r: Float, _ c: Float) -> Float {
        -r * c - sqrt(max(0, r * r * (c * c - 1) + ground * ground))
    }

    private static func march(_ h: Float, _ c: Float) -> SIMD3<Float> {
        let r = ground + h
        guard let far = toTop(r, c) else { return .zero }
        let steps = 48
        var depth = SIMD3<Float>.zero
        for i in 0..<steps {
            // Short steps near the start, where the air is thickest.
            let a = Float(i) / Float(steps), b = Float(i + 1) / Float(steps)
            let t0 = a * a * far, t1 = b * b * far, t = (t0 + t1) / 2
            depth += extinction(sqrt(r * r + t * t + 2 * r * t * c) - ground) * (t1 - t0)
        }
        return SIMD3(exp(-depth.x), exp(-depth.y), exp(-depth.z))
    }

    private static func look(_ table: [SIMD3<Float>], _ h: Float, _ c: Float) -> SIMD3<Float> {
        let y = sqrt(max(h, 0) / 99.9) * Float(rows - 1), x = column(c)
        return blend(table, columns, rows, x, y)
    }

    private static func blend(_ t: [SIMD3<Float>], _ w: Int, _ h: Int, _ x: Float, _ y: Float) -> SIMD3<Float> {
        let x0 = min(max(Int(x), 0), w - 2), y0 = min(max(Int(y), 0), h - 2)
        let fx = min(max(x - Float(x0), 0), 1), fy = min(max(y - Float(y0), 0), 1)
        return t.withUnsafeBufferPointer { p in
            let a = p[y0 * w + x0] * (1 - fx) + p[y0 * w + x0 + 1] * fx
            let b = p[(y0 + 1) * w + x0] * (1 - fx) + p[(y0 + 1) * w + x0 + 1] * fx
            return a * (1 - fy) + b * fy
        }
    }

    /// Light arriving from all sides after two or more bounces, as a series summed to infinity.
    private static func bounced(_ h: Float, _ sun: Float, _ clear: [SIMD3<Float>]) -> SIMD3<Float> {
        let r = ground + h, light = SIMD3(sqrt(max(0, 1 - sun * sun)), sun, 0)
        var second = SIMD3<Float>.zero, share = SIMD3<Float>.zero
        let across = 6, around = 8, steps = 16
        for i in 0..<across {
            let c = (Float(i) + 0.5) / Float(across) * 2 - 1, s = sqrt(1 - c * c)
            for j in 0..<around {
                let a = (Float(j) + 0.5) / Float(around) * 2 * .pi
                let view = SIMD3(s * cos(a), c, s * sin(a))
                let hit = toTop(r, c) == nil
                let far = toTop(r, c) ?? toGround(r, c)
                var through = SIMD3<Float>(repeating: 1)
                for k in 0..<steps {
                    let dt = far / Float(steps), t = (Float(k) + 0.5) * dt
                    let p = SIMD3(0, r, 0) + view * t, pr = simd_length(p), ph = pr - ground
                    let a = air(max(ph, 0))
                    let scatter = rayleigh * a.rayleigh + SIMD3(repeating: mieScatter * a.mie)
                    let ext = simd_max(extinction(ph), SIMD3(repeating: 1e-7))
                    let kept = SIMD3(exp(-ext.x * dt), exp(-ext.y * dt), exp(-ext.z * dt))
                    let gain = through * (SIMD3(repeating: 1) - kept) / ext * scatter
                    second += gain * look(clear, ph, simd_dot(p, light) / pr) / (4 * .pi)
                    share += gain
                    through *= kept
                }
                if hit {
                    let p = SIMD3(0, r, 0) + view * far, n = simd_normalize(p)
                    second += through * look(clear, 0, simd_dot(n, light)) * max(0, simd_dot(n, light)) * 0.2 / .pi
                }
            }
        }
        let n = Float(across * around)
        return second / n / (SIMD3(repeating: 1) - share / n)
    }

    // MARK: Use

    /// The colour of the sun after its light has come through the air to a height.
    func sunlight(_ sine: Float, at height: Float = 0.2) -> SIMD3<Float> {
        // The sun is half a degree wide, so it fades across the horizon instead of switching off.
        let dip = -sqrt(max(0, 1 - pow(Self.ground / (Self.ground + height), 2)))
        let edge = Noise.smooth(dip - 0.012, dip + 0.006, sine)
        return Self.look(clear, height, max(sine, dip + 0.004)) * Self.apricot(sine) * edge
    }

    /// Three wavelengths cannot carry a whole spectrum: they make a low sun lemon yellow. A real one is apricot.
    @inline(__always)
    private static func apricot(_ sine: Float) -> SIMD3<Float> {
        let low = Noise.smooth(0.30, 0.0, sine)
        // The hour before sunset is gold: the blue goes first.
        let gold = Noise.smooth(0.36, 0.16, sine) * Noise.smooth(-0.01, 0.07, sine)
        return SIMD3(1, 1 - 0.36 * low - 0.10 * gold, 1 - 0.20 * low - 0.26 * gold)
    }

    /// Light coming from one direction of the sky. `view` and `sun` have y up.
    /// `haze` thickens the low, dusty air: 1 is a clean day.
    func sky(_ view: SIMD3<Float>, sun: SIMD3<Float>, haze: Float) -> SIMD3<Float> {
        let r = Self.ground + 0.2
        let far = Self.toTop(r, view.y) ?? Self.toGround(r, view.y)
        let mu = simd_dot(view, sun)
        let rayleighPhase = 3 / (16 * Float.pi) * (1 + mu * mu)
        let g: Float = 0.78
        let miePhase = 3 / (8 * Float.pi) * (1 - g * g) * (1 + mu * mu) / ((2 + g * g) * pow(1 + g * g - 2 * g * mu, 1.5))
        var light = SIMD3<Float>.zero, through = SIMD3<Float>(repeating: 1)
        let steps = 22
        // The same correction as for the sun itself, or a low sun leaves the horizon
        // olive. Only down there, though: higher up it would turn the blue of dusk to purple.
        let warm = simd_mix(SIMD3(repeating: 1), SIMD3(1.04, 0.80, 0.86), SIMD3(repeating: Noise.smooth(0.42, 0.05, sun.y) * exp(-max(view.y, 0) * 8)))
        for i in 0..<steps {
            let a = Float(i) / Float(steps), b = Float(i + 1) / Float(steps)
            let t0 = a * a * far, t1 = b * b * far, dt = t1 - t0, t = (t0 + t1) / 2
            let p = SIMD3(0, r, 0) + view * t, pr = simd_length(p), h = max(pr - Self.ground, 0)
            let air = Self.air(h), up = simd_dot(p, sun) / pr
            let ray = Self.rayleigh * air.rayleigh, mie = Self.mieScatter * air.mie * haze
            let ext = simd_max(ray + SIMD3(repeating: Self.mieExtinct * air.mie * haze) + Self.ozone * air.ozone, SIMD3(repeating: 1e-7))
            let kept = SIMD3(exp(-ext.x * dt), exp(-ext.y * dt), exp(-ext.z * dt))
            // The planet's own shadow, climbing after sunset.
            let dip = -sqrt(max(0, 1 - pow(Self.ground / max(pr, Self.ground + 0.01), 2)))
            let lit = Noise.smooth(dip - 0.01, dip + 0.01, up)
            let direct = Self.look(clear, h, up) * lit * warm
            let many = Self.blend(bounce, Self.bounceSize, Self.bounceSize, (up + 1) / 2 * Float(Self.bounceSize - 1), h / 99.1 * Float(Self.bounceSize - 1))
            let source = direct * (ray * rayleighPhase + SIMD3(repeating: mie * miePhase)) + many * (ray + SIMD3(repeating: mie))
            light += through * source * (SIMD3(repeating: 1) - kept) / ext
            through *= kept
        }
        return light
    }
}
