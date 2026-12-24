import SwiftUI

/// A colour written as 0xRRGGBB. Keeping the number (not just a `Color`) lets the tests measure contrast.
struct Paint: Equatable, Hashable, Sendable {
    let hex: UInt32

    init(_ hex: UInt32) { self.hex = hex }

    var channels: (red: Double, green: Double, blue: Double) {
        (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    var color: Color {
        Color(.sRGB, red: channels.red, green: channels.green, blue: channels.blue)
    }

    /// This colour laid over another at the given opacity, as a colour of its own.
    func over(_ ground: Paint, opacity: Double) -> Paint {
        func mix(_ top: Double, _ under: Double) -> UInt32 { UInt32(((top * opacity + under * (1 - opacity)) * 255).rounded()) }
        let (top, under) = (channels, ground.channels)
        return Paint(mix(top.red, under.red) << 16 | mix(top.green, under.green) << 8 | mix(top.blue, under.blue))
    }

    /// WCAG relative luminance.
    var luminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(channels.red) + 0.7152 * linear(channels.green) + 0.0722 * linear(channels.blue)
    }

    func contrast(against other: Paint) -> Double {
        let (light, dark) = (max(luminance, other.luminance), min(luminance, other.luminance))
        return (light + 0.05) / (dark + 0.05)
    }
}

/// Every flat colour in the app, which is one ink on one ground. Quieter text is the same ink, thinner. The only
/// hue is `Heat`, and it is never used as a fill for its own sake.
struct Palette: Equatable, Sendable {
    /// The middle of the ground. `Ground` shades it from `groundHigh` at the top to `groundLow` at the bottom.
    let ground: Paint
    let groundHigh: Paint
    let groundLow: Paint
    /// One step off the ground, for sheets and controls.
    let raised: Paint
    let ink: Paint
    /// The lit edge along the top of a raised surface.
    let edge: Double
    let isBright: Bool

    /// Secondary text. Measured against the least helpful ground it can land on, and still past 4.5 to 1.
    var inkSoft: Paint { ink.over(raised, opacity: isBright ? 0.66 : 0.6) }
    /// Hairlines and unfilled marks. Decorative, so not held to text contrast.
    var rule: Paint { ink.over(ground, opacity: isBright ? 0.13 : 0.12) }
    /// The primary button: ink and ground, swapped.
    var action: Paint { isBright ? ink : Paint(0xFFFFFF) }
    var onAction: Paint { isBright ? Paint(0xFFFFFF) : Paint(0x0A0B0D) }

    static let graphite = Palette(
        ground: Paint(0x0B0C0E), groundHigh: Paint(0x131518), groundLow: Paint(0x060708), raised: Paint(0x17191D),
        ink: Paint(0xF5F6F8), edge: 0.09, isBright: false
    )

    static let aluminium = Palette(
        ground: Paint(0xF4F5F6), groundHigh: Paint(0xFBFBFC), groundLow: Paint(0xE9EBED), raised: Paint(0xFFFFFF),
        ink: Paint(0x0B0C0E), edge: 1, isBright: true
    )

    /// The room that lights every piece of metal in this scheme.
    var studio: Studio { Studio(isBright: isBright) }
}

extension EnvironmentValues {
    /// Follows the colour scheme by itself, so nothing has to install a theme at the root.
    var palette: Palette { colorScheme == .dark ? .graphite : .aluminium }
}
