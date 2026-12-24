import Foundation
import simd

/// What hangs between the viewer and the cloud: curtains of rain or snow under its base, and fog on the water.
struct FrontPainter {
    static let width = 98
    static let height = 213
    let light: Daylight

    /// Premultiplied pixels, or nil in dry clear air.
    func paint() -> Pixels? {
        let m = light.moment
        guard m.fog > 0.01 || m.fall > 0.01 else { return nil }
        let w = Self.width, h = Self.height, out = Store<UInt8>(w * h * 4, 0)
        // Fog is lit from inside by all the light there is, so it is paler than anything behind it.
        let pale = simd_mix((light.above + light.below) * 0.62 + light.sun * 0.05, light.grey * 1.12, SIMD3(repeating: m.cover))
        let mist = Tone.film(pale * light.exposure), veil = Tone.film(simd_mix(light.grey * 0.62, light.below * 1.2, SIMD3(repeating: 0.25)) * light.exposure)
        Parallel.runs(h, of: 24) { band in
            for row in band {
                let y = (Float(row) + 0.5) / Float(h)
                for column in 0..<w {
                    let x = (Float(column) + 0.5) / Float(w)
                    let slow = Noise.drift(SIMD3(x * 2.2, y * 9, 3), octaves: 4, 44)
                    let bank = Noise.smooth(0.44, 0.90, y + slow * 0.10)
                    let fog = m.fog * min(0.10 + 1.0 * bank, 0.97)
                    // Curtains lean a little and are uneven along the base, heavier in the middle.
                    let lean = x + (y - 0.6) * 0.10
                    let folds = 0.55 + 0.75 * Noise.drift(SIMD3(lean * 7, y * 0.6, 9), octaves: 4, 45)
                    let middle = exp(-pow((lean - 0.52) / 0.42, 2))
                    let fall = m.fall * 0.62 * min(max(folds, 0), 1) * middle * Noise.smooth(0.560, 0.655, y) * Noise.smooth(0.90, 0.80, y)
                    let a = 1 - (1 - fog) * (1 - fall)
                    guard a > 0.002 else { continue }
                    let c = simd_mix(veil, mist, SIMD3(repeating: min(fog / max(fog + fall * (1 - fog), 0.001), 1))) * a * 255
                    let o = (row * w + column) * 4
                    out.at[o] = UInt8(min(c.x + 0.5, 255)); out.at[o + 1] = UInt8(min(c.y + 0.5, 255)); out.at[o + 2] = UInt8(min(c.z + 0.5, 255))
                    out.at[o + 3] = UInt8(min(a * 255 + 0.5, 255))
                }
            }
        }
        return out
    }
}
