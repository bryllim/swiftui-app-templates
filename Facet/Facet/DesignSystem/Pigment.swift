import SwiftUI

/// A colour kept as numbers, so light can be mixed into it.
///
/// SwiftUI's `Color` cannot be read back or blended on iOS 17, and the faces of the crown and the charts are shaded
/// by mixing two colours.
struct Pigment: Hashable, Sendable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double = 1

    init(_ hex: UInt32, alpha: Double = 1) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
        self.alpha = alpha
    }

    init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        (self.red, self.green, self.blue, self.alpha) = (red, green, blue, alpha)
    }

    func mixed(with other: Pigment, by amount: Double) -> Pigment {
        let t = min(max(amount, 0), 1)
        return Pigment(red: red + (other.red - red) * t,
                       green: green + (other.green - green) * t,
                       blue: blue + (other.blue - blue) * t,
                       alpha: alpha + (other.alpha - alpha) * t)
    }

    func opacity(_ value: Double) -> Pigment {
        Pigment(red: red, green: green, blue: blue, alpha: alpha * value)
    }

    /// What this looks like laid over an opaque colour.
    func over(_ ground: Pigment) -> Pigment {
        var solid = self
        solid.alpha = 1
        return ground.mixed(with: solid, by: alpha)
    }

    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }

    /// WCAG relative luminance, used by the contrast tests.
    var luminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.040_45 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    func contrast(against other: Pigment) -> Double {
        let (light, dark) = (max(luminance, other.luminance), min(luminance, other.luminance))
        return (light + 0.05) / (dark + 0.05)
    }

    /// White light parted, from violet to red, and clear at both ends. Only ever used as a sliver along an edge.
    static let spectrum = [
        Pigment(0x3B4CFF, alpha: 0), Pigment(0x4A7BFF), Pigment(0x3FD9D0), Pigment(0xE9E26A), Pigment(0xFF8A4A), Pigment(0xFF3F55, alpha: 0)
    ]
}
