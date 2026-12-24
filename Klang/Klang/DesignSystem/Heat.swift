import SwiftUI

/// The one colour in the app. Steel at rest is grey; as effort or completion rises it glows, the way metal does:
/// first a dull ember, then red, orange, and at the very top almost white.
enum Heat {
    private static let stops: [(at: Double, red: Double, green: Double, blue: Double)] = [
        (0, 0.10, 0.02, 0.012), (0.2, 0.36, 0.055, 0.02), (0.42, 0.78, 0.145, 0.03), (0.62, 1, 0.33, 0.05),
        (0.8, 1, 0.58, 0.17), (0.92, 1, 0.82, 0.52), (1, 1, 0.955, 0.86)
    ]

    /// `level` runs from 0, barely visible in the dark, to 1.
    static func color(_ level: Double) -> Color {
        let (red, green, blue) = channels(level)
        return Color(.sRGB, red: red, green: green, blue: blue)
    }

    static func channels(_ level: Double) -> (red: Double, green: Double, blue: Double) {
        let level = min(max(level, 0), 1)
        guard let upper = stops.firstIndex(where: { $0.at >= level }), upper > 0 else {
            return (stops[0].red, stops[0].green, stops[0].blue)
        }
        let low = stops[upper - 1], high = stops[upper]
        let share = (level - low.at) / (high.at - low.at)
        func mix(_ from: Double, _ to: Double) -> Double { from + (to - from) * share }
        return (mix(low.red, high.red), mix(low.green, high.green), mix(low.blue, high.blue))
    }
}
