import CoreGraphics
import Foundation
import simd

/// Paints the open sky behind the cloud: scattered daylight, the sun itself, a closed layer when there is one,
/// and the sea underneath. Small, because a sky has no detail; the screen stretches it.
struct SkyPainter {
    static let width = 131
    static let height = 284
    private static let coarse = SIMD2<Int>(12, 40)

    let light: Daylight

    /// Linear light for the whole window, before exposure.
    private func grid() -> Store<SIMD3<Float>> {
        let n = Self.coarse, out = Store<SIMD3<Float>>(n.x * n.y, .zero), light = light
        let moon = light.moonStrength, haze = light.moment.haze
        Parallel.runs(n.y, of: 5) { rows in
            for j in rows {
                // Rows crowd towards the horizon, where the colour turns fastest.
                let h = Self.lift(Float(j) / Float(n.y - 1))
                for i in 0..<n.x {
                    let x = Float(i) / Float(n.x - 1)
                    let v = Outlook.view(x, Outlook.horizon - h / Outlook.span)
                    var c = Atmosphere.shared.sky(v, sun: light.sunView, haze: haze) + Daylight.night * (1 + 0.9 * exp(-h / 9))
                    if moon > 0 { c += Atmosphere.shared.sky(v, sun: light.moonView, haze: 1) * SIMD3(0.72, 0.90, 1.15) * moon }
                    out.at[j * n.x + i] = c
                }
            }
        }
        return out
    }

    private static let highest = Outlook.horizon * Outlook.span
    private static func lift(_ t: Float) -> Float { 0.25 + t * t * (highest - 0.25) }

    /// Screen colours, 8 bits each.
    func paint() -> Pixels {
        let w = Self.width, h = Self.height, n = Self.coarse, grid = grid(), light = light, m = light.moment
        let out = Store<UInt8>(w * h * 4, 255)
        let deck = SkyTexture.shared
        let sunAt = Outlook.place(m.sun), sunColour = Atmosphere.shared.sunlight(sin(m.sun.height * .pi / 180))
        let clear = 1 - m.cover
        // Low sun shines through more air, so its glare spreads and outshines the sky around it.
        // High up it goes behind the words, and there it is held back so that they can still be read.
        let glare = (0.10 + 0.16 * Noise.smooth(22, 3, m.sun.height)) * (1 - 0.86 * Noise.smooth(0.52, 0.28, sunAt.y))
        let tall = Float(h) / Float(w), high = Noise.smooth(6, 30, m.sun.height), merge = 0.8 + 4.5 * high
        @Sendable func open(_ x: Float, _ lift: Float) -> SIMD3<Float> {
            let gx = x * Float(n.x - 1), gy = sqrt(max(lift - 0.25, 0) / (Self.highest - 0.25)) * Float(n.y - 1)
            let i = min(Int(gx), n.x - 2), j = min(Int(gy), n.y - 2), fx = gx - Float(i), fy = gy - Float(j)
            let a = grid.at[j * n.x + i] * (1 - fx) + grid.at[j * n.x + i + 1] * fx
            let b = grid.at[(j + 1) * n.x + i] * (1 - fx) + grid.at[(j + 1) * n.x + i + 1] * fx
            return a * (1 - fy) + b * fy
        }
        /// Sky at a height above the horizon, with the closed layer, and the sun with its glare when asked for.
        @Sendable func sky(_ x: Float, _ lift: Float, _ direct: Bool) -> SIMD3<Float> {
            // By day damp air near the water scatters blue, where dust alone would leave it a dull grey.
            var c = open(x, lift) * simd_mix(SIMD3(repeating: 1), SIMD3(0.80, 0.96, 1.16), SIMD3(repeating: high * exp(-lift / 11)))
            let y = Outlook.horizon - lift / Outlook.span
            let dx = x - sunAt.x, dy = (y - sunAt.y) * tall, far = sqrt(dx * dx + dy * dy)
            // A lens turns a disc this bright into a ball of light with no edge, inside a wide halo.
            if direct {
                let ball = 2.6 * exp(-pow(far / 0.034, 2)) + 0.62 * exp(-far * 17) + 0.13 * exp(-far * 5.5)
                c += sunColour * ball * glare
            }
            if m.cover > 0 {
                // Its folds are lost in the damp air lower down, and rain leaves a pale band open along the horizon.
                let t = 0.5 + (deck.layer(x, y) - 0.5) * Noise.smooth(12, 40, lift), heavy = max(m.gloom, 0)
                let through = sunColour * exp(-far * 5.5) * 0.030 * (1 - max(m.gloom, 0))
                let grey = light.grey * (0.70 + 0.62 * t) * (0.86 - 0.22 * heavy + (0.34 + 0.95 * heavy) * exp(-lift / (11 + 5 * heavy))) + through
                // The thin place: a torn, pale opening low on the right, brighter the darker the rest of the weather.
                let gx = (x - 0.92) / 0.50, gy = (lift - 15) / (lift > 15 ? 13 : 9)
                let tear = exp(-gx * gx - gy * gy)
                // Shafts lean out of it through the rain, each one soft and none quite like the next.
                let turn = (x - 1.10) / max(46 - lift, 8) * 34, shaft = Noise.smooth(0.40, 0.85, Noise.value(SIMD3(turn * 5.5, 0.5, 2), 61))
                let beams = shaft * exp(-pow((x - 0.70) / 0.42, 2)) * Noise.smooth(34, 16, lift) * Noise.smooth(-1, 7, lift)
                let pale = light.grey * SIMD3(1.06, 1.0, 0.92) * (tear * (0.25 + 4.6 * heavy) + beams * 1.7 * heavy)
                c = simd_mix(c, grey + pale, SIMD3(repeating: Noise.smooth(0, 1, m.cover * (0.82 + 0.36 * t))))
            }
            // Towns under the horizon colour the low air, most of all when a closed sky throws their light back.
            return c + light.town * (0.10 * exp(-lift / 5) + 0.22 * m.cover * exp(-lift / 13))
        }
        Parallel.runs(h, of: 24) { band in
            for row in band {
                let y = (Float(row) + 0.5) / Float(h)
                for column in 0..<w {
                    let x = (Float(column) + 0.5) / Float(w)
                    let lift = (Outlook.horizon - y) * Outlook.span
                    var c = sky(x, max(lift, 0.3), true)
                    if lift < merge {
                        // Haze hides the line where water and sky meet, over a longer stretch when the air is bright.
                        let water = Self.sea(x: x, down: max(-lift, 0), sunAt: sunAt, sun: sunColour * clear, light: light, sky: sky)
                        c = simd_mix(c, water, SIMD3(repeating: Noise.smooth(merge, -2.6 - merge * 0.6, lift)))
                    }
                    c = Tone.film(c * light.exposure)
                    // Less than one step of noise, so slow gradients do not settle into bands.
                    let grain = Noise.unit(Noise.hash(Int32(column), Int32(row), 7, 3)) - 0.5
                    let v = simd_clamp(c * 255 + grain + 0.5, .zero, SIMD3(repeating: 255))
                    let o = (row * w + column) * 4
                    out.at[o] = UInt8(v.x); out.at[o + 1] = UInt8(v.y); out.at[o + 2] = UInt8(v.z)
                }
            }
        }
        return out
    }

    /// Open water seen from a height: it mirrors the low sky, more the closer to the horizon, and carries a path of sun.
    private static func sea(x: Float, down: Float, sunAt: SIMD2<Float>, sun: SIMD3<Float>, light: Daylight, sky: (Float, Float, Bool) -> SIMD3<Float>) -> SIMD3<Float> {
        let mirror = 0.10 + 0.52 * exp(-down / 2.4)
        let seen = (sky(x, 1.5 + down * 1.4, false) + sky(x, 4 + down * 2.6, false)) / 2
        var c = seen * mirror + light.above * SIMD3(0.020, 0.040, 0.055)
        let spread = 0.030 + down * 0.012
        let path = exp(-pow((x - sunAt.x) / spread, 2)) * exp(-down / 9)
        let low = Noise.smooth(-1, 2, light.moment.sun.height) * Noise.smooth(40, 8, light.moment.sun.height)
        c += sun * path * low * 0.05
        return c
    }
}

/// The underside of a closed layer of cloud, worked out once and reused for every grey day.
final class SkyTexture: Sendable {
    static let shared = SkyTexture()
    private static let w = 160, h = 260
    private let values: [Float]

    private init() {
        let w = Self.w, h = Self.h, out = Store<Float>(w * h, 0)
        Parallel.rows(h) { row in
            for column in 0..<w {
                let v = Outlook.view(Float(column) / Float(w - 1), Float(row) / Float(h - 1) * Outlook.horizon)
                // The layer is a flat ceiling, so its folds crowd together towards the horizon.
                let far = 1 / (max(v.y, 0) + 0.10)
                let p = SIMD3(v.x * far * 1.7, 0.5, v.z * far * 1.7)
                let bend = SIMD3(Noise.drift(p * 0.9 + 4, octaves: 3, 5), 0, Noise.drift(p * 0.9 - 8, octaves: 3, 6)) * 0.55
                let n = Noise.drift(p + bend, octaves: 5, 9) * 0.75 + (Noise.billow(p * 1.3 + bend, 12) - 0.5) * 0.35
                out.at[row * w + column] = min(max(0.5 + n * 1.15, 0), 1)
            }
        }
        values = Array(UnsafeBufferPointer(start: out.at, count: out.count))
    }

    func layer(_ x: Float, _ y: Float) -> Float {
        let gx = min(max(x, 0), 0.9999) * Float(Self.w - 1), gy = min(max(y / Outlook.horizon, 0), 0.9999) * Float(Self.h - 1)
        let i = Int(gx), j = Int(gy), fx = gx - Float(i), fy = gy - Float(j)
        return values.withUnsafeBufferPointer { p in
            let o = j * Self.w + i
            let a = p[o] + (p[o + 1] - p[o]) * fx, b = p[o + Self.w] + (p[o + Self.w + 1] - p[o + Self.w]) * fx
            return a + (b - a) * fy
        }
    }
}
