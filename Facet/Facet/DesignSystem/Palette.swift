import SwiftUI

/// Black or white, and nothing with a hue. Colour is only ever found inside a stone.
struct Palette: Hashable, Sendable {
    var isDark: Bool

    var ground: Pigment
    /// Sheets and other surfaces, one step off the ground.
    var raised: Pigment
    var text: Pigment
    var textQuiet: Pigment
    /// Marks that are present but not lit. At least 3:1.
    var outline: Pigment
    var hairline: Pigment
    /// The one full-strength button.
    var fill: Pigment
    var onFill: Pigment

    /// The faces of the crown along the bottom: turned from the light, and turned to it.
    var faceShade: Pigment
    var faceLight: Pigment
    /// The bright line where two of its faces meet.
    var edge: Pigment
    /// Laid over a page while a sheet is in front of it.
    var scrim: Pigment

    /// The same palette for things that lie on a sheet, where the ground is the sheet itself.
    var onSheet: Palette {
        var palette = self
        palette.ground = raised
        return palette
    }
}

extension Palette {
    static let dark = Palette(
        isDark: true,
        ground: Pigment(0x000000), raised: Pigment(0x101012),
        text: Pigment(0xF5F5F7), textQuiet: Pigment(0xF5F5F7, alpha: 0.62),
        outline: Pigment(0xF5F5F7, alpha: 0.44), hairline: Pigment(0xF5F5F7, alpha: 0.13),
        fill: Pigment(0xF5F5F7), onFill: Pigment(0x08080A),
        faceShade: Pigment(0x0B0B0D), faceLight: Pigment(0x3A3A40), edge: Pigment(0xFFFFFF),
        scrim: Pigment(0x000000, alpha: 0.66))

    static let light = Palette(
        isDark: false,
        ground: Pigment(0xF5F5F7), raised: Pigment(0xFFFFFF),
        text: Pigment(0x0B0B0D), textQuiet: Pigment(0x0B0B0D, alpha: 0.64),
        outline: Pigment(0x0B0B0D, alpha: 0.52), hairline: Pigment(0x0B0B0D, alpha: 0.12),
        fill: Pigment(0x0B0B0D), onFill: Pigment(0xF8F8FA),
        faceShade: Pigment(0xE2E2E6), faceLight: Pigment(0xFFFFFF), edge: Pigment(0xFFFFFF),
        scrim: Pigment(0x0B0B0D, alpha: 0.34))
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
private struct PaletteReader: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.environment(\.palette, scheme == .dark ? .dark : .light)
    }
}

extension View {
    func facetPalette() -> some View { modifier(PaletteReader()) }
}
