import Foundation

/// The shape and temper of the glass. Every form is the same few numbers, so any two can be mixed and the
/// glass can pass smoothly from one to the other.
struct GlassForm: Hashable, Sendable {
    var width: Double
    var height: Double
    /// 2 is an ellipse. Above that the sides fill out towards a soft square.
    var fullness: Double
    /// Draws the top in and lets the foot spread, as a hanging drop does.
    var hang: Double
    /// Swells the edge in three places, one of them the top, so the glass stands open and lifted.
    var lobes: Double
    /// How far one side is turned over onto the other.
    var fold: Double
    /// Radians, clockwise.
    var turn: Double
    /// Light held inside. 1 is ordinary clear glass, 0 is glass gone dark.
    var glow: Double
    /// How restless the surface is when left alone.
    var stir: Double

    /// Where a fold starts, before turning.
    static let nick = -0.15

    static func mood(_ mood: Mood) -> GlassForm {
        switch mood {
        case .bright: GlassForm(width: 1.02, height: 1.02, fullness: 2.1, lobes: 0.060, turn: 0.10, glow: 1.35, stir: 1.2)
        case .tender: GlassForm(width: 0.84, height: 1.10, fullness: 2.05, hang: 0.17, turn: 0.16, glow: 1.12, stir: 0.8)
        case .calm: GlassForm(stir: 0.55)
        case .clear: GlassForm(width: 0.98, height: 0.98, fullness: 2.7, turn: 0.10, glow: 1.05, stir: 0.7)
        case .low: GlassForm(width: 1.18, height: 0.74, fullness: 2.25, hang: 0.07, glow: 0.82, stir: 0.4)
        case .restless: GlassForm(width: 0.98, height: 1.05, fullness: 2.15, fold: 1, turn: -0.34, glow: 0.98, stir: 1.8)
        }
    }

    init(
        width: Double = 1, height: Double = 1, fullness: Double = 2, hang: Double = 0, lobes: Double = 0,
        fold: Double = 0, turn: Double = 0, glow: Double = 1, stir: Double = 1
    ) {
        self.width = width
        self.height = height
        self.fullness = fullness
        self.hang = hang
        self.lobes = lobes
        self.fold = fold
        self.turn = turn
        self.glow = glow
        self.stir = stir
    }

    init(blend: MoodBlend) {
        var sum = Array(repeating: 0.0, count: 9)
        for mood in Mood.allCases where blend[mood] != 0 {
            for (index, value) in Self.mood(mood).values.enumerated() { sum[index] += value * blend[mood] }
        }
        self.init()
        values = sum
    }

    /// The same numbers in a row, for mixing and animating.
    var values: [Double] {
        get { [width, height, fullness, hang, lobes, fold, turn, glow, stir] }
        set {
            guard newValue.count == 9 else { return }
            (width, height, fullness) = (newValue[0], newValue[1], newValue[2])
            (hang, lobes, fold) = (newValue[3], newValue[4], newValue[5])
            (turn, glow, stir) = (newValue[6], newValue[7], newValue[8])
        }
    }

    /// Distance from the centre to the edge in the direction `angle`, where a plain circle is 1.
    func reach(_ angle: Double) -> Double {
        let local = angle - turn
        let c = cos(local), s = sin(local)
        let power = max(1.6, fullness)
        var reach = pow(pow(abs(c / width), power) + pow(abs(s / height), power), -1 / power)
        // `s` is 1 at the foot, because y grows downwards.
        reach *= 1 + hang * (s - 0.35 * cos(2 * local))
        reach *= 1 + lobes * cos(3 * (local + .pi / 2))
        reach *= 1 + fold * (0.07 * cos(2 * local - 2.4) + 0.04 * cos(3 * local + 0.6))
        // A nick in the edge where the fold begins.
        let fromNick = atan2(sin(local - Self.nick), cos(local - Self.nick))
        reach *= 1 - fold * 0.085 * exp(-fromNick * fromNick / 0.055)
        // Liquid at rest is never quite round.
        reach *= 1 + stir * (0.012 * sin(2 * angle + 1.26) + 0.008 * sin(3 * angle - 0.98))
        return reach
    }
}
