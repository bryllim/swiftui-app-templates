import Foundation
import simd

/// Prints a colourless cloud under the light of one moment. Two clouds can be printed as one while the weather
/// changes: each tears into patches and thins out like real vapour, instead of fading like a photograph.
struct CloudPrinter {
    let light: Daylight
    /// Prints darker below 1, for a cloud that has to stand on a pale ground.
    var strength: Float = 1

    /// Red, green, blue and alpha, premultiplied.
    func print(_ parts: [(plate: CloudPlate, amount: Float)]) -> Pixels? {
        guard let first = parts.first?.plate else { return nil }
        let w = first.width, h = first.height
        let parts = parts.filter { $0.plate.width == w && $0.amount > 0.002 }
        let out = Store<UInt8>(w * h * 4, 0)
        let light = light, exposure = light.exposure * strength
        let sun = light.moment.sun.blend, moon = light.moment.moon.blend
        let sunny = light.sun * exposure * 0.32, moony = light.moon * exposure * 0.40
        let rim = light.rim * exposure * 0.5, gap = Daylight.gap.blend, useRim = Tone.luminance(rim) > 0.0004
        let useSun = Tone.luminance(sunny) > 0.0004, useMoon = Tone.luminance(moony) > 0.0004
        let above = light.above * exposure * 1.0, below = (light.below + light.town * 0.55) * exposure * 0.8
        let heavy = min(max(light.moment.gloom, 0) * 1.3, 1)
        let veil = (light.above + light.below) * exposure * 0.5
        let mist = 0.05 + light.moment.fog * 0.25
        for part in parts {
            let plate = part.plate, amount = part.amount, isWhole = part.amount >= 0.999, wear = Wear.map(w, h)
            let unpack = CloudPlate.unpack, up = CloudPlate.above * w * h, down = CloudPlate.below * w * h, suns = CloudPlate.firstSun * w * h
            Parallel.runs(h, of: 32) { rows in
                unpack.withUnsafeBufferPointer { un in
                    let maps = plate.maps.at
                    for i in rows.lowerBound * w..<rows.upperBound * w {
                        let a8 = maps[i]
                        if a8 == 0 { continue }
                        var a = Float(a8) * (1 / 255)
                        if !isWhole {
                            // Thickness, not opacity, is what the weather changes, and never everywhere at once.
                            let left = Noise.smooth(0, 0.62, amount * 1.62 - wear.at[i]), thin = left * left
                            if thin <= 0.001 { continue }
                            let depth = min(-log(max(1 - a, 0.004)), 5.5) * 1.6
                            a = 1 - exp(-depth * thin)
                        }
                        var s: Float = 0, m: Float = 0, g: Float = 0
                        if useSun { for (key, share) in sun { s += un[Int(maps[suns + key * w * h + i])] * share } }
                        if useMoon { for (key, share) in moon { m += un[Int(maps[suns + key * w * h + i])] * share } }
                        if useRim { for (key, share) in gap { g += un[Int(maps[suns + key * w * h + i])] * share } }
                        // Under thick weather only the shoulders are lit, and the belly goes dark.
                        var u = un[Int(maps[up + i])]
                        u = Noise.mix(u, u * u * 1.35, t: heavy)
                        var c = sunny * s + moony * m + rim * max(g - 0.34, 0) + above * u + below * un[Int(maps[down + i])]
                        c = simd_mix(c, veil, SIMD3(repeating: mist))
                        let v = Tone.film(c) * a * 255
                        let o = i * 4, rest = 1 - a
                        out.at[o] = UInt8(min(v.x + Float(out.at[o]) * rest + 0.5, 255))
                        out.at[o + 1] = UInt8(min(v.y + Float(out.at[o + 1]) * rest + 0.5, 255))
                        out.at[o + 2] = UInt8(min(v.z + Float(out.at[o + 2]) * rest + 0.5, 255))
                        out.at[o + 3] = UInt8(min(a * 255 + Float(out.at[o + 3]) * rest + 0.5, 255))
                    }
                }
            }
        }
        return out
    }

    /// Lightning by itself, as light to be added over the printed cloud.
    func glow(_ plate: CloudPlate, amount: Float) -> Pixels? {
        guard plate.isLit else { return nil }
        let n = plate.width * plate.height, out = Store<UInt8>(n * 4, 0), colour = SIMD3<Float>(0.90, 0.88, 1.0) * 2.1
        Parallel.runs(n, of: plate.width * 32) { range in
            guard let glow = plate.glow else { return }
            let behind = plate.map(CloudPlate.firstSun + 7), front = plate.map(CloudPlate.firstSun + 16)
            for i in range where glow[i] > 0 {
                // Light from inside comes out through the folds, so it is shaped by the same relief as light from behind.
                let folds = CloudPlate.unpack[Int(behind[i])] * 0.55 + CloudPlate.unpack[Int(front[i])] * 0.9, shape = min(0.10 + folds * folds * 2.2, 1.7)
                let v = CloudPlate.unpack[Int(glow[i])] * shape * Float(plate.alpha[i]) / 255 * amount
                // Rolls off instead of clipping, so the hottest part keeps its shape.
                let lit = colour * v, c = lit / (SIMD3(repeating: 1) + lit * 0.72) * 255
                out.at[i * 4] = UInt8(c.x); out.at[i * 4 + 1] = UInt8(c.y); out.at[i * 4 + 2] = UInt8(c.z)
                out.at[i * 4 + 3] = UInt8(max(c.x, max(c.y, c.z)))
            }
        }
        return out
    }
}
