import SwiftUI

/// The colours one light gives off, for a warmth between cool white (0) and amber (1).
/// These four are the only hues in the app.
struct Temperature: Hashable, Sendable {
    /// The hottest point of the source.
    var core: Pigment
    /// Most of the sphere's face.
    var face: Pigment
    /// The edge of the sphere, where the glass is thickest and the colour deepest.
    var limb: Pigment
    /// What it throws on its surroundings.
    var glow: Pigment

    init(core: Pigment, face: Pigment, limb: Pigment, glow: Pigment) {
        (self.core, self.face, self.limb, self.glow) = (core, face, limb, glow)
    }

    private init(warmth: Double, along stops: [Temperature]) {
        let position = min(max(warmth, 0), 1) * Double(stops.count - 1)
        let index = min(Int(position), stops.count - 2)
        let (a, b, t) = (stops[index], stops[index + 1], position - Double(index))
        self.init(core: a.core.mixed(with: b.core, by: t), face: a.face.mixed(with: b.face, by: t),
                  limb: a.limb.mixed(with: b.limb, by: t), glow: a.glow.mixed(with: b.glow, by: t))
    }

    static func inTheDark(_ warmth: Double) -> Temperature { Temperature(warmth: warmth, along: darkStops) }
    static func inDaylight(_ warmth: Double) -> Temperature { Temperature(warmth: warmth, along: daylightStops) }

    private static let darkStops = [
        Temperature(core: Pigment(0xFFFFFF), face: Pigment(0xF3F6FF), limb: Pigment(0xD5DEF2), glow: Pigment(0xBAC6E0)),
        Temperature(core: Pigment(0xFFFFFF), face: Pigment(0xFFF8EC), limb: Pigment(0xEEDCC0), glow: Pigment(0xD6C0A0)),
        Temperature(core: Pigment(0xFFFDF7), face: Pigment(0xFFE9C8), limb: Pigment(0xF2BD80), glow: Pigment(0xDC9C5C)),
        Temperature(core: Pigment(0xFFF7E6), face: Pigment(0xFFD69C), limb: Pigment(0xF0A04E), glow: Pigment(0xDB8234))
    ]

    /// White light has nothing to stand out against in a pale room, so there every light is
    /// gold: a thin, cool one in the morning that thickens to amber by the evening.
    private static let daylightStops = [
        Temperature(core: Pigment(0xFFFFFF), face: Pigment(0xFFF7E1), limb: Pigment(0xEFDDB0), glow: Pigment(0xDEC792)),
        Temperature(core: Pigment(0xFFFFF8), face: Pigment(0xFFF0C6), limb: Pigment(0xF2D286), glow: Pigment(0xE2B863)),
        Temperature(core: Pigment(0xFFFBF0), face: Pigment(0xFFE2B0), limb: Pigment(0xF3B665), glow: Pigment(0xE09A48)),
        Temperature(core: Pigment(0xFFF5E2), face: Pigment(0xFFCF90), limb: Pigment(0xF0953C), glow: Pigment(0xDB7726))
    ]
}

extension Palette {
    func temperature(_ warmth: Double) -> Temperature {
        isDark ? .inTheDark(warmth) : .inDaylight(warmth)
    }
}
