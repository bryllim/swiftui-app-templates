import SwiftUI

/// A colour held as light, in OKLab, where equal steps look equal. Mixing two moods here passes through
/// colours that belong between them, where mixing in sRGB passes through grey.
struct Tone: Equatable, Sendable {
    var lab: SIMD3<Double>

    init(lab: SIMD3<Double>) { self.lab = lab }

    init(_ hex: UInt32) {
        let encoded = SIMD3(Double((hex >> 16) & 0xFF), Double((hex >> 8) & 0xFF), Double(hex & 0xFF)) / 255
        let r = Self.linear(encoded.x), g = Self.linear(encoded.y), b = Self.linear(encoded.z)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        lab = SIMD3(
            0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0258040110 * l + 0.7827717662 * m - 0.8086757660 * s
        )
    }

    /// Encoded sRGB, each channel in 0...1.
    var rgb: SIMD3<Double> {
        let l = pow(lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z, 3)
        let m = pow(lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z, 3)
        let s = pow(lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z, 3)
        return SIMD3(
            Self.encoded(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
            Self.encoded(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
            Self.encoded(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
        )
    }

    var color: Color { Color(rgb) }

    /// The same hue with its lightness and chroma scaled.
    func scaled(light: Double, chroma: Double) -> Tone {
        Tone(lab: SIMD3(lab.x * light, lab.y * chroma, lab.z * chroma))
    }

    /// How colourful it is.
    var chroma: Double { (lab.y * lab.y + lab.z * lab.z).squareRoot() }

    /// Several colours of light mixed.
    ///
    /// Two hues from opposite sides, amber and violet say, cancel out and leave mud halfway. How much colour was
    /// lost that way is measured, and most of it given back as something lighter and a little towards rose,
    /// which is what the sky does between the same two.
    static func blend(_ parts: [(tone: Tone, share: Double)]) -> Tone {
        var sum = SIMD3<Double>.zero, expected = 0.0
        for part in parts {
            sum += part.tone.lab * part.share
            expected += part.tone.chroma * part.share
        }
        var mixed = Tone(lab: sum)
        let lost = max(0, expected - mixed.chroma)
        guard lost > 0.004 else { return mixed }
        let toward = SIMD2(sum.y + lost * 0.55, sum.z + lost * 0.12)
        let length = max(0.0001, (toward.x * toward.x + toward.y * toward.y).squareRoot())
        let chroma = mixed.chroma + lost * 0.72
        mixed.lab = SIMD3(sum.x + min(0.07, lost * 0.75), toward.x / length * chroma, toward.y / length * chroma)
        return mixed
    }

    private static func linear(_ value: Double) -> Double {
        value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }

    private static func encoded(_ value: Double) -> Double {
        let clipped = min(1, max(0, value))
        return clipped <= 0.0031308 ? clipped * 12.92 : 1.055 * pow(clipped, 1 / 2.4) - 0.055
    }
}

extension Color {
    init(_ rgb: SIMD3<Double>, opacity: Double = 1) {
        self.init(.sRGB, red: rgb.x, green: rgb.y, blue: rgb.z, opacity: opacity)
    }

    init(hex: UInt32) {
        self.init(SIMD3(Double((hex >> 16) & 0xFF), Double((hex >> 8) & 0xFF), Double(hex & 0xFF)) / 255)
    }
}

/// Arithmetic used all over the light and glass code.
func mix(_ from: SIMD3<Double>, _ to: SIMD3<Double>, _ amount: Double) -> SIMD3<Double> {
    from + (to - from) * min(1, max(0, amount))
}

func smoothstep(_ low: Double, _ high: Double, _ value: Double) -> Double {
    let t = min(1, max(0, (value - low) / (high - low)))
    return t * t * (3 - 2 * t)
}

/// A list of numbers that SwiftUI can animate.
struct AnimatableNumbers: VectorArithmetic, Sendable {
    var values: [Double]

    static let zero = AnimatableNumbers(values: [])

    static func + (lhs: Self, rhs: Self) -> Self { combine(lhs, rhs, +) }
    static func - (lhs: Self, rhs: Self) -> Self { combine(lhs, rhs, -) }

    mutating func scale(by factor: Double) { for index in values.indices { values[index] *= factor } }

    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }

    /// `zero` has no length of its own, so the shorter side counts as noughts.
    private static func combine(_ lhs: Self, _ rhs: Self, _ operation: (Double, Double) -> Double) -> Self {
        let count = max(lhs.values.count, rhs.values.count)
        return Self(values: (0..<count).map { index in
            operation(index < lhs.values.count ? lhs.values[index] : 0, index < rhs.values.count ? rhs.values[index] : 0)
        })
    }
}
