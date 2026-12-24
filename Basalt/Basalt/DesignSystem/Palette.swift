import SwiftUI

/// Black volcanic sand by moonlight, or pale ash by day. Neither has a colour of its own.
/// The one cold light, `moon`, falls only on the ridge being drawn.
struct Palette: Hashable, Sendable {
    var isDark: Bool
    /// What the sand looks like from far enough away, and the first thing shown at launch.
    var ground: Pigment
    /// The brightest the sand gets under text. Contrast is measured against this.
    var groundLit: Pigment
    var text: Pigment
    var textQuiet: Pigment
    /// Icons at rest. At least 3:1.
    var mark: Pigment
    var hairline: Pigment
    var fill: Pigment
    var onFill: Pigment
    var moon: Pigment
    /// What anything lying on the sand throws on it.
    var shadow: Pigment
    /// Sheets: smooth slate laid over the sand.
    var raised: Pigment
    var scrim: Pigment
    /// The light that catches the edge of a sheet.
    var rim: Pigment
}

extension Palette {
    static let dark = Palette(
        isDark: true, ground: Pigment(0x2B2B2E), groundLit: Pigment(0x3A3A3D),
        text: Pigment(0xF4F6F9), textQuiet: Pigment(0xF4F6F9, alpha: 0.68), mark: Pigment(0xF4F6F9, alpha: 0.72),
        hairline: Pigment(0xF4F6F9, alpha: 0.14), fill: Pigment(0xF4F6F9), onFill: Pigment(0x0C0C0E),
        moon: Pigment(0xCFE2FF), shadow: Pigment(0x000000, alpha: 0.62),
        raised: Pigment(0x1A1A1C), scrim: Pigment(0x000000, alpha: 0.55), rim: Pigment(0xFFFFFF, alpha: 0.18))

    static let light = Palette(
        isDark: false, ground: Pigment(0xD3D4D8), groundLit: Pigment(0xCFD2D7),
        text: Pigment(0x101114), textQuiet: Pigment(0x101114, alpha: 0.68), mark: Pigment(0x101114, alpha: 0.72),
        hairline: Pigment(0x101114, alpha: 0.14), fill: Pigment(0x101114), onFill: Pigment(0xF7F8FA),
        moon: Pigment(0xF2F8FF), shadow: Pigment(0x2A2E36, alpha: 0.26),
        raised: Pigment(0xF1F2F4), scrim: Pigment(0x1A1C22, alpha: 0.34), rim: Pigment(0xFFFFFF, alpha: 0.95))
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = Palette.dark
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

private struct PaletteReader: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.environment(\.palette, scheme == .dark ? .dark : .light)
    }
}

extension View {
    /// Chooses the palette from the colour scheme in force below it.
    func basaltPalette() -> some View { modifier(PaletteReader()) }
}
