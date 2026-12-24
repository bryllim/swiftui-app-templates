import SwiftUI

/// The room's colours. Everything is neutral: the only colour on screen comes from a record.
struct Palette: Sendable, Equatable {
    var isNight: Bool
    /// Behind everything.
    var ground: Color
    /// The top of the plinth, where light falls on it.
    var plinth: Color
    var ink: Color
    /// For secondary words: the same ink, still 4.5 to 1.
    var quiet: Color
    /// For marks that carry no words.
    var faint: Color
    /// A row that has been picked up off a sheet.
    var lifted: Color

    static let day = Palette(isNight: false, ground: Color(white: 0.945), plinth: Color(white: 0.985), ink: Color(white: 0.05),
                             quiet: Color(white: 0.05, opacity: 0.66), faint: Color(white: 0.05, opacity: 0.16), lifted: Color(white: 0.93))
    static let night = Palette(isNight: true, ground: Color(white: 0.030), plinth: Color(white: 0.105), ink: Color(white: 0.95),
                               quiet: Color(white: 0.95, opacity: 0.64), faint: Color(white: 0.95, opacity: 0.18), lifted: Color(white: 0.16))
}

private struct PaletteKey: EnvironmentKey { static let defaultValue = Palette.night }

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

private struct PaletteModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View { content.environment(\.palette, scheme == .dark ? .night : .day) }
}

extension View {
    /// Goes on the root, and on every preview.
    func lacquerPalette() -> some View { modifier(PaletteModifier()) }
}

extension Color {
    /// `Color.mix(with:by:)` needs iOS 18, and the room is only ever grey.
    func mix(_ other: Color, _ share: Double) -> Color {
        let a = resolve(in: EnvironmentValues()), b = other.resolve(in: EnvironmentValues()), t = Float(share)
        return Color(.sRGB, red: Double(a.red + (b.red - a.red) * t), green: Double(a.green + (b.green - a.green) * t), blue: Double(a.blue + (b.blue - a.blue) * t))
    }
}
