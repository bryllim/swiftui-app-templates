import SkyEngine
import SwiftUI

/// The colour of words over the sky, chosen by measuring the picture behind them.
///
/// White is used whenever the sky is dark enough, or very nearly: a faint graduated filter makes up the difference.
/// Skies paler than that, such as fog and snow, get dark words and no filter.
struct Ink: Equatable, Sendable {
    var isLight: Bool
    /// How much the filter behind the words takes away, 0...1.
    var filter: Double

    static let light = Color(red: 1, green: 1, blue: 1)
    /// Night blue, not black, so it belongs to the same sky.
    static let dark = Color(red: 0.035, green: 0.065, blue: 0.125)
    /// What the filter at the foot of the screen is made of: deep water, so pale haze sinks into blue and not into grey.
    static let deep = Color(red: 0.05, green: 0.10, blue: 0.19)
    /// What every word has to reach against what is behind it.
    static let contrast = 4.5

    /// The ground of pages that show many skies, and of sheets in the dark: the last blue before black.
    static let night = Color(red: 0.030, green: 0.048, blue: 0.092)
    /// Sheets are plain, near white or near black, because the sky is the only place colour comes from.
    static func paper(_ scheme: ColorScheme) -> Color { scheme == .dark ? Color(red: 0.052, green: 0.078, blue: 0.134) : Color(red: 0.985, green: 0.989, blue: 0.996) }
    /// How much black lies over the page behind a sheet.
    static func scrim(_ scheme: ColorScheme) -> Double { scheme == .dark ? 0.46 : 0.42 }
    static func onSheet(_ scheme: ColorScheme) -> Ink { Ink(isLight: scheme == .dark) }

    var color: Color { isLight ? Self.light : Self.dark }

    /// The brightest ground white can stand on and the darkest one dark ink can, each with a little to spare.
    static let brightest = (1.05 / (contrast * 1.05)) - 0.05
    static let darkest = (0.0056 + 0.05) * contrast * 1.04 - 0.05
    /// A sky that could carry dark words gets them once white would need a filter this strong.
    private static let turning = 0.14

    /// - Parameter current: The ink in use, which is kept while it still works so that words do not flicker at the border.
    ///   `onWater` is for words whose filter is deep water, which gives off a little light and so has to be stronger than black.
    init(over ground: ClosedRange<Float>, current: Ink?, onWater: Bool = false) {
        let low = Double(ground.lowerBound), high = Double(ground.upperBound)
        let needed = high <= Self.brightest ? 0 : 1 - pow(Self.brightest / high, 1 / 2.2)
        let darkWorks = low >= Self.darkest
        let limit = Self.turning + (current.map { $0.isLight ? 0.04 : -0.04 } ?? 0)
        isLight = needed <= limit || !darkWorks
        // As stored values, which is how one colour is laid over another.
        let stored = pow(high, 1 / 2.2), most = pow(Self.brightest, 1 / 2.2), water = 0.128
        filter = !isLight ? 0 : onWater && needed > 0 ? min((stored - most) / (stored - water), 1) : needed
    }

    /// White words on the detail page stand on deep water laid over the sky, just strong enough that even the quiet ones,
    /// at `quiet` of full strength, can be read against the brightest part of it.
    static let quiet = 0.74
    static func depth(over brightest: Float) -> Double {
        let c = pow(Double(brightest), 1 / 2.2)
        return min(max((c - 0.31) / (c - 0.10), 0), 0.80)
    }

    init(isLight: Bool, filter: Double = 0) {
        self.isLight = isLight
        self.filter = filter
    }
}

private struct InkKey: EnvironmentKey {
    static let defaultValue = Ink(isLight: true)
}

extension EnvironmentValues {
    var ink: Ink {
        get { self[InkKey.self] }
        set { self[InkKey.self] = newValue }
    }
}
