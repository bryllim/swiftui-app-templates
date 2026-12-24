import SwiftUI

/// Everything that isn't light. The colour in this app comes from the aura, so type and lines stay neutral.
struct Palette: Equatable, Sendable {
    /// Type and icons.
    var strong: Color
    /// The same shade further away. Thinned, not greyed, so it darkens with whatever light is behind it.
    var soft: Color
    /// What is there before any light, and what the launch screen shows.
    var ground: Color
    /// Lines, empty days, anything that is not read.
    var hairline: Color
    /// What a sheet is made of. More of it at the top, where the light comes from.
    var veilTop: Color
    var veilBottom: Color
    /// The lit edge of a sheet.
    var edge: Color
    /// The one strong button on a screen, and the type on it.
    var solid: Color
    var onSolid: Color

    static let day = Palette(
        strong: Color(hex: 0x15171E), soft: Color(hex: 0x15171E).opacity(0.72), ground: Color(hex: 0xF8F9FB), hairline: Color(hex: 0x15171E).opacity(0.13),
        veilTop: .white.opacity(0.66), veilBottom: .white.opacity(0.30), edge: .white,
        solid: Color(hex: 0x15171E), onSolid: .white
    )

    static let night = Palette(
        strong: Color(hex: 0xF4F4F7), soft: Color(hex: 0xF4F4F7).opacity(0.70), ground: Color(hex: 0x06070A), hairline: .white.opacity(0.15),
        veilTop: .white.opacity(0.082), veilBottom: .white.opacity(0.030), edge: .white.opacity(0.42),
        solid: Color(hex: 0xF7F7F9), onSolid: Color(hex: 0x0B0C10)
    )

    static func resolve(_ scheme: ColorScheme) -> Palette { scheme == .dark ? .night : .day }
}

/// Reads the palette for the current appearance.
@propertyWrapper
struct Shades: DynamicProperty {
    @Environment(\.colorScheme) private var scheme
    var wrappedValue: Palette { Palette.resolve(scheme) }
}

/// The spacing scale.
enum Space {
    static let hair: CGFloat = 4
    static let small: CGFloat = 8
    static let snug: CGFloat = 12
    static let regular: CGFloat = 16
    static let roomy: CGFloat = 24
    static let wide: CGFloat = 40
    /// From the edge of the screen to type.
    static let margin: CGFloat = 28
    /// From the edge of the screen to the edge of a sheet.
    static let gutter: CGFloat = 10
}
