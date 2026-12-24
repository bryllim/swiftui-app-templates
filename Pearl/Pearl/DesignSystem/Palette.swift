import SwiftUI

/// A colour with a light and a dark reading, resolved wherever it is drawn.
struct Tone: ShapeStyle, Hashable, Sendable {
    let light: UInt32
    let dark: UInt32
    var lightOpacity = 1.0
    var darkOpacity = 1.0

    func resolve(in environment: EnvironmentValues) -> Color {
        color(environment.colorScheme)
    }

    func color(_ scheme: ColorScheme) -> Color {
        let hex = scheme == .dark ? dark : light
        return Color(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: scheme == .dark ? darkOpacity : lightOpacity
        )
    }

    func faded(_ amount: Double) -> Tone {
        Tone(light: light, dark: dark, lightOpacity: lightOpacity * amount, darkOpacity: darkOpacity * amount)
    }
}

/// A black room, or a white one. Everything is the ink colour at some strength; the only hue is
/// nacre, which appears where light touches something, and one red for money past its limit.
enum Palette {
    static let ground = Tone(light: 0xFFFFFF, dark: 0x000000)
    /// The navigation bar and notices: one step off the ground.
    static let raised = Tone(light: 0xF3F4F6, dark: 0x131315)
    /// Sheets. White on white needs no tint: the dimmed page behind sets it apart.
    static let sheet = Tone(light: 0xFFFFFF, dark: 0x0E0E10)
    /// The lit top edge of anything raised.
    static let edge = Tone(light: 0xFFFFFF, dark: 0xFFFFFF, lightOpacity: 1, darkOpacity: 0.14)

    static let ink = Tone(light: 0x0B0B0D, dark: 0xFFFFFF)
    /// Supporting text. Holds 4.5:1 on the ground and on raised surfaces.
    static let inkSoft = ink.at(light: 0.62, dark: 0.62)
    /// Marks that are not text: idle icons, the plan line.
    static let inkFaint = ink.at(light: 0.34, dark: 0.36)
    static let hairline = ink.at(light: 0.1, dark: 0.13)
    /// Stand-ins for content that is still loading.
    static let skeleton = ink.at(light: 0.08, dark: 0.17)
    /// Behind the chosen one of a few, and under a pressed key.
    static let lit = ink.at(light: 0.07, dark: 0.12)
    /// Text and icons on a surface filled with ink.
    static let onInk = Tone(light: 0xFFFFFF, dark: 0x000000)
    /// Laid over the page behind a sheet.
    static let scrim = Tone(light: 0x0B0B0D, dark: 0x000000, lightOpacity: 0.28, darkOpacity: 0.66)

    /// Over budget. Nothing else is ever red.
    static let over = Tone(light: 0xC4262E, dark: 0xFF5A58)

    /// Lit things on a white page, where full ink would be a hole rather than a light.
    static let graphite = Tone(light: 0x474A52, dark: 0xFFFFFF)
    static let rose = Tone(light: 0xE3A9B8, dark: 0xF0C2CD)
    static let blue = Tone(light: 0x9DB4E0, dark: 0xB9CBF2)
    static let green = Tone(light: 0x9FCDB9, dark: 0xBCE3D3)
}

private extension Tone {
    func at(light: Double, dark: Double) -> Tone {
        Tone(light: self.light, dark: self.dark, lightOpacity: light, darkOpacity: dark)
    }
}
