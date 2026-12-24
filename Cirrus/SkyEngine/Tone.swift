import Foundation
import simd

/// From light in the scene to colour on the screen, the way film does it: shadows with a toe, highlights that
/// roll off, and very bright colours that wash towards white instead of turning into flat orange or cyan.
enum Tone {
    private static let steps = 2048
    /// Indexed by x / (x + 0.5), which gives every stop of light its fair share of the table.
    private static let curve: [Float] = (0..<steps).map { i in
        let v = min(Float(i) / Float(steps - 1), 0.9995)
        let x = v * 0.5 / (1 - v)
        let film = x * (x * 1.62 + 0.10) / (x * (x * 1.60 + 0.72) + 0.10)
        return film <= 0.0031308 ? film * 12.92 : 1.055 * pow(min(film, 1), 1 / 2.4) - 0.055
    }

    /// Screen colour, 0...1 and already gamma encoded.
    @inline(__always)
    static func film(_ light: SIMD3<Float>) -> SIMD3<Float> {
        // Dye layers bleed into one another, more where the light is strong; that is what washes out the brightest colours.
        let grey = luminance(light), rich = simd_max(SIMD3(repeating: grey) + (light - SIMD3(repeating: grey)) * 1.16, .zero)
        let bleed = 0.030 + 0.055 * min(grey, 2)
        let x = rich * (1 - bleed * 3) + SIMD3(repeating: (rich.x + rich.y + rich.z) * bleed)
        let v = x / (x + 0.5) * Float(steps - 1)
        let i = SIMD3<Int32>(v)
        return curve.withUnsafeBufferPointer { SIMD3($0[Int(i.x)], $0[Int(i.y)], $0[Int(i.z)]) }
    }

    @inline(__always)
    static func luminance(_ c: SIMD3<Float>) -> Float { simd_dot(c, SIMD3(0.2126, 0.7152, 0.0722)) }
}
