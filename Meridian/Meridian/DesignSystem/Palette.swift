import SwiftUI

/// Graphite and black, or bare aluminium and a cool white. The one colour is the yellow of airfield signs,
/// and it is only ever on what comes next.
struct Palette: Hashable, Sendable {
    var isDark: Bool
    var ground: Pigment
    /// The ground of the plan by night. In the dark this is black and the day is a little lighter.
    var night: Pigment
    var day: Pigment
    /// Sheets and other surfaces, one step off the ground.
    var raised: Pigment
    var text: Pigment
    var textQuiet: Pigment
    /// Icons, ticks and lines that carry meaning. At least 3:1.
    var outline: Pigment
    var hairline: Pigment
    /// The one full-strength button.
    var fill: Pigment
    var onFill: Pigment
    var scrim: Pigment
    /// Black on yellow in both appearances, as on the sign.
    var sign: Pigment
    var onSign: Pigment
    /// The metal of the ruler at the foot of the screen, from its lit edge to its shaded one, and what is cut into it.
    var metalLight: Pigment
    var metalMiddle: Pigment
    var metalShade: Pigment
    var metalEdge: Pigment
}

extension Palette {
    /// Day and night on the rulers, stronger than behind the plan because they are the point of the picture.
    var dayBand: Pigment { isDark ? text.opacity(0.26) : text.opacity(0.02) }
    var nightBand: Pigment { isDark ? text.opacity(0.03) : text.opacity(0.22) }

    /// A bar of metal standing on a ruler, from its lit side to its shaded one.
    var barLight: Pigment { isDark ? Pigment(0xE9EBEE) : Pigment(0x7C8087) }
    var barMiddle: Pigment { isDark ? Pigment(0x9A9DA3) : Pigment(0x3E4147) }
    var barShade: Pigment { isDark ? Pigment(0x55585E) : Pigment(0x1B1D20) }

    static let dark = Palette(
        isDark: true, ground: Pigment(0x000000), night: Pigment(0x000000), day: Pigment(0x17181B), raised: Pigment(0x131416),
        text: Pigment(0xF3F4F6), textQuiet: Pigment(0xF3F4F6, alpha: 0.62), outline: Pigment(0xF3F4F6, alpha: 0.46), hairline: Pigment(0xF3F4F6, alpha: 0.12),
        fill: Pigment(0xF3F4F6), onFill: Pigment(0x0A0A0B), scrim: Pigment(0x000000, alpha: 0.66),
        sign: Pigment(0xFFC400), onSign: Pigment(0x0A0A0B),
        metalLight: Pigment(0x34363A), metalMiddle: Pigment(0x1E1F22), metalShade: Pigment(0x101113), metalEdge: Pigment(0xE6E8EC))

    static let light = Palette(
        isDark: false, ground: Pigment(0xF5F6F7), night: Pigment(0xDDE0E5), day: Pigment(0xF5F6F7), raised: Pigment(0xFFFFFF),
        text: Pigment(0x121316), textQuiet: Pigment(0x121316, alpha: 0.68), outline: Pigment(0x121316, alpha: 0.56), hairline: Pigment(0x121316, alpha: 0.13),
        fill: Pigment(0x121316), onFill: Pigment(0xF8F9FA), scrim: Pigment(0x2A2D33, alpha: 0.38),
        sign: Pigment(0xFFC400), onSign: Pigment(0x0A0A0B),
        metalLight: Pigment(0xF4F5F6), metalMiddle: Pigment(0xDCDEE1), metalShade: Pigment(0xBFC2C7), metalEdge: Pigment(0xFFFFFF))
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
    func meridianPalette() -> some View { modifier(PaletteReader()) }
}
