import SwiftUI

/// The room the lights hang in. Two complete rooms: black, and a pale neutral grey.
/// Nothing here has a hue. Colour only ever comes from `Temperature`.
struct Palette: Hashable, Sendable {
    var isDark: Bool

    var ground: Pigment
    /// The faint pool in the middle of an unlit room, which keeps it from looking switched off.
    var pool: Pigment
    /// Sheets and other surfaces, one step off the ground.
    var raised: Pigment

    var text: Pigment
    var textQuiet: Pigment
    /// Icons and marks that are present but not lit. At least 3:1.
    var outline: Pigment
    var hairline: Pigment

    /// The one full-strength button.
    var fill: Pigment
    var onFill: Pigment
    var scrim: Pigment

    /// The unlit sphere, from where it catches the room's light to its shaded side.
    var bodyLight: Pigment
    var bodyMid: Pigment
    var bodyShade: Pigment
    /// What the unlit side of a part-lit sphere darkens towards.
    var nightSide: Pigment
    /// The thin line of light along the top of an unlit sphere.
    var rim: Pigment
    var shadow: Pigment
}

extension Palette {
    static let dark = Palette(
        isDark: true,
        ground: Pigment(0x000000), pool: Pigment(0x0F0F11), raised: Pigment(0x121214),
        text: Pigment(0xF6F5F3), textQuiet: Pigment(0xF6F5F3, alpha: 0.6),
        outline: Pigment(0xF6F5F3, alpha: 0.46), hairline: Pigment(0xF6F5F3, alpha: 0.1),
        fill: Pigment(0xF6F5F3), onFill: Pigment(0x0A0A0A), scrim: Pigment(0x000000, alpha: 0.66),
        bodyLight: Pigment(0x232326), bodyMid: Pigment(0x0C0C0D), bodyShade: Pigment(0x020203),
        nightSide: Pigment(0x000000),
        rim: Pigment(0xFFFFFF), shadow: Pigment(0x000000))

    static let light = Palette(
        isDark: false,
        ground: Pigment(0xD9D9DC), pool: Pigment(0xE9E9EB), raised: Pigment(0xF1F1F3),
        text: Pigment(0x161618), textQuiet: Pigment(0x161618, alpha: 0.7),
        outline: Pigment(0x161618, alpha: 0.58), hairline: Pigment(0x161618, alpha: 0.12),
        fill: Pigment(0x161618), onFill: Pigment(0xFAFAFA), scrim: Pigment(0x3A3A3E, alpha: 0.4),
        bodyLight: Pigment(0xFBFBFC), bodyMid: Pigment(0xE4E4E6), bodyShade: Pigment(0xB0B0B4),
        nightSide: Pigment(0x98979B),
        rim: Pigment(0xFFFFFF), shadow: Pigment(0x4A4A52))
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

/// Chooses the palette from the colour scheme in force below it.
struct PaletteReader: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.environment(\.palette, scheme == .dark ? .dark : .light)
    }
}

extension View {
    func lumenPalette() -> some View { modifier(PaletteReader()) }
}
