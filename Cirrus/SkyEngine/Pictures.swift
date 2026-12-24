import CoreGraphics
import Foundation
import simd

/// Turns raw pixels into images, and makes the few small pictures that never change: rain, snow, stars and the moon.
public enum Pictures {
    private static let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    /// The picture takes the pixels over as they are and lets them go when it goes itself, so nothing is copied.
    static func image(_ pixels: Pixels, width: Int, height: Int, opaque: Bool) -> CGImage? {
        let held = Unmanaged.passRetained(pixels)
        guard let provider = CGDataProvider(dataInfo: held.toOpaque(), data: pixels.at, size: pixels.count, releaseData: { held, _, _ in
            if let held { Unmanaged<Pixels>.fromOpaque(held).release() }
        }) else {
            held.release()
            return nil
        }
        let alpha: CGImageAlphaInfo = opaque ? .noneSkipLast : .premultipliedLast
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// White with varying opacity, from numbers 0...1.
    private static func white(_ values: [Float], width: Int, height: Int) -> CGImage? {
        let bytes = Pixels(values.count * 4, 0)
        for (i, v) in values.enumerated() {
            let b = UInt8(min(max(v, 0), 1) * 255 + 0.5)
            for c in 0..<4 { bytes[i * 4 + c] = b }
        }
        return image(bytes, width: width, height: height, opaque: false)
    }

    /// A tile of falling streaks that repeats without a seam in both directions.
    public static func rain(width: Int = 420, height: Int = 760, drops: Int, long: ClosedRange<Float>, seed: UInt64) -> CGImage? {
        var v = [Float](repeating: 0, count: width * height), dice = Dice(seed)
        for _ in 0..<drops {
            let x = dice.roll(0, Float(width)), y = dice.roll(0, Float(height))
            let length = dice.roll(long.lowerBound, long.upperBound), bright = pow(dice.roll(), 2.2) * 0.75 + 0.12
            let wide = dice.roll(0.45, 0.95)
            for s in 0..<Int(length) {
                // Brightest near the leading end, trailing off behind, as motion blur does.
                let along = Float(s) / length, a = bright * sin(.pi * pow(along, 1.6))
                let row = (Int(y) + s) % height
                for d in -1...1 {
                    let column = Int(x) + d, off = abs(Float(column) + 0.5 - x) / wide
                    guard off < 1 else { continue }
                    let i = row * width + (column + width) % width
                    v[i] = min(v[i] + a * (1 - off), 1)
                }
            }
        }
        return white(v, width: width, height: height)
    }

    /// Snow out of focus and in focus, again without a seam.
    public static func snow(width: Int = 420, height: Int = 760, flakes: Int, size: ClosedRange<Float>, seed: UInt64) -> CGImage? {
        var v = [Float](repeating: 0, count: width * height), dice = Dice(seed)
        for _ in 0..<flakes {
            let x = dice.roll(0, Float(width)), y = dice.roll(0, Float(height)), r = size.lowerBound + pow(dice.roll(), 2.5) * (size.upperBound - size.lowerBound)
            let bright = dice.roll(0.35, 0.95) / max(1, r * 0.55), reach = Int(r * 1.8) + 1
            for dy in -reach...reach {
                for dx in -reach...reach {
                    let px = Int(x) + dx, py = Int(y) + dy
                    let d = simd_length(SIMD2(Float(px) + 0.5 - x, Float(py) + 0.5 - y)) / r
                    let i = ((py + height) % height) * width + (px + width) % width
                    v[i] = min(v[i] + bright * exp(-d * d * 1.7), 1)
                }
            }
        }
        return white(v, width: width, height: height)
    }

    /// A square of stars, far larger than the window so it can turn with the hours. A few are bright, most are not.
    public static func stars(side: Int) -> CGImage? {
        let bytes = Pixels(side * side * 4, 0)
        var dice = Dice(2026)
        for _ in 0..<1500 {
            let x = dice.roll(2, Float(side - 3)), y = dice.roll(2, Float(side - 3))
            let bright = min(0.10 + 0.55 * pow(dice.roll(), 5) + 0.45 * pow(dice.roll(), 22), 1), r = 0.62 + bright * 0.75
            // Hot stars are blue and cool ones amber, both only just.
            let warm = dice.roll(-1, 1), tint = SIMD3<Float>(1 + 0.10 * warm, 1, 1 - 0.14 * warm)
            for dy in -3...3 {
                for dx in -3...3 {
                    let px = Int(x) + dx, py = Int(y) + dy
                    guard px >= 0, py >= 0, px < side, py < side else { continue }
                    let d = simd_length(SIMD2(Float(px) + 0.5 - x, Float(py) + 0.5 - y)) / r
                    let a = bright * exp(-d * d) + bright * bright * 0.10 / (1 + d * d * 2)
                    guard a > 0.004 else { continue }
                    let i = (py * side + px) * 4, c = simd_min(tint * a, SIMD3(repeating: 1)) * 255
                    bytes[i] = max(bytes[i], UInt8(c.x)); bytes[i + 1] = max(bytes[i + 1], UInt8(c.y)); bytes[i + 2] = max(bytes[i + 2], UInt8(c.z))
                    bytes[i + 3] = max(bytes[i], bytes[i + 1], bytes[i + 2])
                }
            }
        }
        return image(bytes, width: side, height: side, opaque: false)
    }

    /// The moon as it looks tonight. `phase` runs 0 new, 0.5 full, 1 new again; light comes from the right while it waxes.
    public static func moon(side: Int, phase: Float) -> CGImage? {
        let bytes = Pixels(side * side * 4, 0)
        let angle = phase * 2 * .pi, sun = SIMD3<Float>(sin(angle), 0, -cos(angle)), r = Float(side) / 2 - 2
        for row in 0..<side {
            for column in 0..<side {
                let p = SIMD2(Float(column) + 0.5 - Float(side) / 2, Float(side) / 2 - Float(row) - 0.5) / r, d = simd_length(p)
                guard d < 1 + 1.5 / r else { continue }
                let n = SIMD3(p.x, p.y, sqrt(max(0, 1 - d * d)))
                // Dust scatters light back the way it came, so the full moon is as bright at its edge as in the middle.
                let lit = pow(max(simd_dot(n, sun), 0), 0.55)
                let seas = Noise.smooth(-0.10, 0.34, Noise.drift(n * 1.55 + SIMD3(4.2, 1.1, 0.4), octaves: 4, 5))
                let rough = Noise.drift(n * 7, octaves: 4, 6) * 0.10
                let pits = pow(Noise.billow(n * 4.2, 8), 9) * 0.16
                let ground = 0.98 - seas * 0.40 + rough + pits
                let edge = min(max((1 - d) * r + 0.5, 0), 1)
                let light = lit * ground * edge
                let c = simd_clamp(SIMD3(1.0, 0.975, 0.92) * light, .zero, SIMD3(repeating: 1)) * 255
                let i = (row * side + column) * 4
                bytes[i] = UInt8(c.x); bytes[i + 1] = UInt8(c.y); bytes[i + 2] = UInt8(c.z)
                bytes[i + 3] = UInt8(max(c.x, 0.16 * edge * 255 * min(lit * 6 + 0.15, 1)))
            }
        }
        return image(bytes, width: side, height: side, opaque: false)
    }
}
