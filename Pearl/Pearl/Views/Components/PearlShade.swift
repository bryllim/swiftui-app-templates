import SwiftUI

/// How bright the pearl is, and what colour, where its surface faces the light more or less squarely.
/// The large pearl and the small marks are drawn differently but shaded alike.
struct PearlShade {
    let light: PearlLight
    let isDark: Bool

    /// Screen colour, 0 to 1 a channel, for a surface turned `facing` of the way to the light (1 is square on).
    func channels(facing: Double) -> (red: Double, green: Double, blue: Double) {
        // Light soaks a little way into nacre, so it reaches past the geometric edge of shadow.
        let wrap = 0.16
        let soaked = max((facing + wrap) / (1 + wrap), 0)
        let lit = light.key * pow(soaked, 1.35) * (isDark ? 1.35 : 1.75)
        // White walls lift the shadow a little. Any more and the ball goes flat.
        let fill = isDark ? light.fill : 0.045 + light.fill * 2.6

        // Shadow falls off cool, and the edge of the light runs through rose before it turns white.
        let edge = bell(facing, at: 0.12, width: 0.2) * light.film
        let shoulder = bell(facing, at: 0.5, width: 0.22) * light.film
        let warm = 1 - light.alarm * (isDark ? 0.24 : 0.1)
        return (
            red: screen((lit + 0.95 * fill) * (1 + edge * 0.12 - shoulder * 0.04)),
            green: screen((0.985 * lit + 0.98 * fill) * (1 - edge * 0.08 + shoulder * 0.01) * warm),
            blue: screen((0.965 * lit + 1.05 * fill) * (1 + edge * 0.02 + shoulder * 0.05) * warm)
        )
    }

    func colour(facing: Double) -> Color {
        let shade = channels(facing: facing)
        return Color(.sRGB, red: shade.red, green: shade.green, blue: shade.blue)
    }

    /// From light, where adding works, to screen colour. Bright values roll off rather than clip.
    private func screen(_ channel: Double) -> Double {
        let rolled = 1 - exp(-max(channel, 0) * 1.2)
        return rolled <= 0.0031308 ? rolled * 12.92 : 1.055 * pow(rolled, 1 / 2.4) - 0.055
    }

    private func bell(_ value: Double, at middle: Double, width: Double) -> Double {
        let distance = (value - middle) / width
        return exp(-distance * distance)
    }
}
