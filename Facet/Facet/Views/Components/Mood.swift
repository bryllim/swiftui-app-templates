import Lapidary
import simd

/// How the stone carries itself. It has no face: everything is said by light, posture and whether it is whole.
enum Mood: String, CaseIterable, Hashable, Sendable {
    /// Nothing learned yet.
    case rough
    /// Something is due, or being fetched. Nearly dark, with one edge catching the light.
    case waiting
    /// In use, in full light.
    case studying
    /// Every face cut and lit.
    case brilliant
    /// Left too long. All there, but the light has gone from it.
    case dull
    /// Something went wrong: cleaved in two.
    case split

    /// How much of the room's light reaches it.
    var exposure: Float {
        switch self {
        case .rough: 1
        case .waiting: 0.075
        case .studying: 1
        case .brilliant: 1.12
        case .dull: 0.2
        case .split: 0.86
        }
    }

    /// How far apart the halves are, in stone widths over two.
    var gap: Float { self == .split ? 0.34 : 0 }

    /// The angles it rests at: tipped back, turned about its own axis, and leaning.
    var posture: simd_quatf {
        let (tip, spin, lean): (Float, Float, Float) = switch self {
        case .rough: (-24, 20, -10)
        case .waiting: (-40, 12, -14)
        case .studying: (-28, 12, -8)
        case .brilliant: (-20, 0, 0)
        case .dull: (-52, 30, -20)
        case .split: (-18, 8, -12)
        }
        return Self.turn(lean, [0, 0, 1]) * Self.turn(tip, [1, 0, 0]) * Self.turn(spin, [0, 0, 1])
    }

    /// The lamp that stays on when nobody is touching it.
    var lamp: (from: SIMD3<Float>, power: Float) {
        switch self {
        case .waiting: ([-0.80, 0.56, 0.20], 11)
        case .brilliant: ([-0.3, 0.6, 0.74], 0.45)
        default: ([-0.4, 0.6, 0.7], 0)
        }
    }

    private static func turn(_ degrees: Float, _ axis: SIMD3<Float>) -> simd_quatf {
        simd_quatf(angle: degrees * .pi / 180, axis: axis)
    }
}

/// Everything about a stone that can be asked for from outside. Changing any of it is animated by the turntable.
struct StoneLook: Hashable, Sendable {
    var choice: StoneChoice
    /// 0 is the rock as it was found, 1 is every face cut.
    var share: Double
    var mood: Mood
    /// Small enough to be a button, and so always lit well enough to be made out.
    var isMark = false

    /// How much of the room's light reaches it. In a white room a mark in shade would look like coal, so it is hardly dimmed.
    func exposure(isDark: Bool) -> Float {
        guard isMark, mood == .waiting else { return mood.exposure }
        return isDark ? 0.42 : 1.15
    }

    var lampPower: Float { isMark && mood == .waiting ? 2.4 : mood.lamp.power }

    /// The app's own stone, for messages that belong to no deck.
    static func mascot(_ mood: Mood) -> StoneLook {
        let share: Double = switch mood {
        case .rough: 0
        case .waiting: 0.8
        case .studying: 0.62
        case .brilliant, .split: 1
        case .dull: 0.7
        }
        return StoneLook(choice: StoneChoice(cut: .round, seed: 5), share: share, mood: mood)
    }
}

extension StoneChoice {
    func stone(share: Float, gap: Float) -> Stone {
        let cut: Lapidary.Cut = switch cut {
        case .round: .round
        case .cushion: .cushion
        case .pear: .pear
        case .emerald: .emerald
        case .hexagon: .hexagon
        case .kite: .kite
        }
        let tone: Lapidary.Stone.Body = switch body {
        case .clear: .clear
        case .smoke: .smoke
        case .black: .black
        }
        return Stone(cut: cut, body: tone, progress: Double(share), seed: seed, split: gap)
    }
}
