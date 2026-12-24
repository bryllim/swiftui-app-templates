import Foundation

/// Everything about a side that depends only on the distance from the spindle, worked out once
/// for about every half pixel.
struct Rings {
    /// 1 where there are grooves, 0 where the resin is smooth.
    private(set) var groove: [Float]
    /// How strongly the grooves here answer the light, around 1.
    private(set) var tone: [Float]
    /// How far this ring's reflection is dragged round, in radians. Neighbouring rings disagree slightly,
    /// which is what makes the sheen look brushed instead of airbrushed.
    private(set) var drag: [Float]
    private let last: Float

    init(_ cut: Cut, radius: Int, seed: UInt32) {
        let count = max(radius * 2, 64)
        groove = [Float](repeating: 0, count: count + 1)
        tone = [Float](repeating: 1, count: count + 1)
        drag = [Float](repeating: 0, count: count + 1)
        last = Float(count)
        let pixel = 1 / Float(radius)
        for index in 0...count {
            let r = Float(index) / Float(count)
            var (cutHere, loud): (Float, Float) = (0, 0.5)
            for band in cut.bands where r <= band.outer + pixel && r >= band.inner - pixel {
                cutHere = min(step(band.inner - pixel, band.inner + pixel, r), 1 - step(band.outer - pixel, band.outer + pixel, r))
                if !band.loudness.isEmpty {
                    let along = clamp((band.outer - r) / max(band.outer - band.inner, 0.001)) * Float(band.loudness.count - 1)
                    let low = Int(along), high = min(low + 1, band.loudness.count - 1)
                    loud = mix(band.loudness[low], band.loudness[high], along - Float(low))
                }
            }
            // The lead-in and the run-out carry a few widely spaced turns.
            let isLead = r > Disc.leadIn && r < 0.982, isRunOut = r < (cut.bands.last?.inner ?? 0.45) && r > Disc.label + 0.022
            if isLead { cutHere = max(cutHere, bell((r - 0.966) / pixel, 0.9) * 0.7) }
            if isRunOut {
                let turn = ((r - Disc.label) / 0.026).truncatingRemainder(dividingBy: 1)
                cutHere = max(cutHere, bell((turn - 0.5) * 0.026 / pixel, 0.8) * 0.55)
            }
            groove[index] = cutHere
            let fine = Noise.value(r * Float(radius) * 0.9, 0, seed) - 0.5
            let middle = Noise.value(r * 150, 3, seed) - 0.5
            let broad = Noise.value(r * 26, 7, seed) - 0.5
            tone[index] = max(0.62 + loud * 0.62 + fine * 0.5 + middle * 0.34 + broad * 0.22, 0.12)
            drag[index] = (Noise.value(r * Float(radius) * 0.5, 11, seed) - 0.5) * 0.07 + (Noise.value(r * 60, 13, seed) - 0.5) * 0.045
        }
    }

    @inline(__always) func at(_ r: Float) -> (groove: Float, tone: Float, drag: Float) {
        let place = clamp(r) * last, low = Int(place), high = min(low + 1, Int(last)), t = place - Float(low)
        return (mix(groove[low], groove[high], t), mix(tone[low], tone[high], t), mix(drag[low], drag[high], t))
    }
}

/// Smooth repeatable noise, 0 to 1.
enum Noise {
    @inline(__always) static func hash(_ x: Int32, _ y: Int32, _ seed: UInt32) -> Float {
        var h = UInt32(bitPattern: x) &* 374_761_393 &+ UInt32(bitPattern: y) &* 668_265_263 &+ seed &* 2_246_822_519
        h = (h ^ (h >> 13)) &* 1_274_126_177
        h ^= h >> 16
        return Float(h & 0xFFFF) / 65_535
    }

    @inline(__always) static func value(_ x: Float, _ y: Float, _ seed: UInt32) -> Float {
        let fx = x.rounded(.down), fy = y.rounded(.down)
        let ix = Int32(fx), iy = Int32(fy)
        let tx = (x - fx) * (x - fx) * (3 - 2 * (x - fx)), ty = (y - fy) * (y - fy) * (3 - 2 * (y - fy))
        return mix(mix(hash(ix, iy, seed), hash(ix &+ 1, iy, seed), tx), mix(hash(ix, iy &+ 1, seed), hash(ix &+ 1, iy &+ 1, seed), tx), ty)
    }

    @inline(__always) static func cloud(_ x: Float, _ y: Float, _ seed: UInt32) -> Float {
        value(x, y, seed) * 0.5 + value(x * 2.03 + 7.1, y * 2.03 + 3.7, seed) * 0.27 + value(x * 4.1 + 1.3, y * 4.1 + 9.2, seed) * 0.15
            + value(x * 8.3 + 5.5, y * 8.3 + 2.6, seed) * 0.08
    }
}
