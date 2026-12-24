import SwiftUI

/// Plain sRGB numbers, so a colour can be mixed and measured as well as drawn.
struct RGB: Sendable, Hashable {
    var red, green, blue: Double

    init(_ hex: UInt32) {
        red = Double(hex >> 16 & 0xFF) / 255
        green = Double(hex >> 8 & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    private init(_ red: Double, _ green: Double, _ blue: Double) { (self.red, self.green, self.blue) = (red, green, blue) }

    /// This colour laid over another at some opacity.
    func over(_ ground: RGB, opacity: Double) -> RGB {
        func mix(_ a: Double, _ b: Double) -> Double { b + (a - b) * opacity }
        return RGB(mix(red, ground.red), mix(green, ground.green), mix(blue, ground.blue))
    }

    var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    var color: Color { Color(.sRGB, red: red, green: green, blue: blue) }
}

/// A colour with a day and a night value. Quieter tones are the same colour at a lower opacity.
struct Tone: ShapeStyle, Sendable, Hashable {
    let light: RGB
    let dark: RGB
    var opacity = 1.0

    func resolve(in environment: EnvironmentValues) -> Color { rgb(environment.colorScheme).color.opacity(opacity) }

    func rgb(_ scheme: ColorScheme) -> RGB { scheme == .dark ? dark : light }

    /// What the eye gets once this tone is on a ground. For checking contrast.
    func seen(on ground: Tone, _ scheme: ColorScheme) -> RGB { rgb(scheme).over(ground.rgb(scheme), opacity: opacity) }

    fileprivate func at(_ opacity: Double) -> Tone { Tone(light: light, dark: dark, opacity: opacity) }
}

/// Retheme here. There is no accent colour: black is the accent, and white is at night.
extension ShapeStyle where Self == Tone {
    static var ground: Tone { Tone(light: RGB(0xFFFFFF), dark: RGB(0x000000)) }
    static var type: Tone { Tone(light: RGB(0x0A0A0A), dark: RGB(0xF5F5F3)) }
    static var typeSoft: Tone { .type.at(0.6) }
    /// Hairlines.
    static var rule: Tone { .type.at(0.16) }
    /// Behind words that cannot be pressed.
    static var hollow: Tone { .type.at(0.06) }
    /// Where something is about to be, and the light that passes over it. Solid, so shapes that overlap stay one shape.
    static var pale: Tone { Tone(light: RGB(0xECECEC), dark: RGB(0x1A1A1A)) }
    static var paleLit: Tone { Tone(light: RGB(0xF7F7F7), dark: RGB(0x3C3C3C)) }
}
