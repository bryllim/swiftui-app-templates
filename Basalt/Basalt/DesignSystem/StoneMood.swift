import Relief
import SwiftUI

/// What the stone has to say, said with water and light.
enum StoneMood: String, CaseIterable, Identifiable, Sendable {
    /// Nothing yet. Dry and matt.
    case settled
    /// A length is being chosen. Damp, and turned to the light.
    case awake
    /// A session is running. Wet, with a lit edge that goes round once a minute.
    case working
    /// Paused, or on a break. Drying in low light.
    case resting
    /// A session is done. The whole rim is lit.
    case finished
    /// Something went wrong. A hairline split with light in it.
    case cracked

    var id: String { rawValue }

    var finish: StoneFinish {
        switch self {
        case .settled: StoneFinish(wet: 0, key: 0.75, fill: 0.9, rim: 0.05)
        case .awake: StoneFinish(wet: 0.86, key: 1, fill: 1, rim: 0.18)
        case .working: StoneFinish(wet: 1, key: 1, fill: 1, rim: 0.28)
        case .resting: StoneFinish(wet: 0.42, key: 0.42, fill: 1.2, rim: 0.08)
        case .finished: StoneFinish(wet: 1, key: 1.4, fill: 1.5, rim: 1)
        case .cracked: StoneFinish(wet: 0.18, key: 0.7, fill: 0.9, rim: 0.05, crack: 1)
        }
    }
}

extension Pebble {
    /// The stone's edge at a mean radius. Two numbers to a wave: how much it pushes out sideways,
    /// and how much on the diagonal.
    func outline(radius: CGFloat) -> Outline {
        switch self {
        case .egg: Outline(radius: radius, two: SIMD2(0.058, -0.088), three: SIMD2(0.022, 0.010), four: SIMD2(0.004, -0.006))
        case .river: Outline(radius: radius, two: SIMD2(0.150, -0.050), three: SIMD2(-0.018, 0.012), four: SIMD2(0.018, -0.010))
        case .loaf: Outline(radius: radius, two: SIMD2(0.090, 0.060), three: SIMD2(0.010, -0.034), four: SIMD2(-0.012, 0.004))
        case .round: Outline(radius: radius, two: SIMD2(-0.020, -0.034), three: SIMD2(0.012, -0.010))
        case .wedge: Outline(radius: radius, two: SIMD2(0.030, -0.050), three: SIMD2(-0.050, 0.030), four: SIMD2(0.006, 0.008))
        case .long: Outline(radius: radius, two: SIMD2(-0.110, -0.140), three: SIMD2(0.012, 0.018), four: SIMD2(-0.008, 0.022))
        }
    }

    /// For VoiceOver.
    var name: String {
        switch self {
        case .egg: "Egg-shaped stone"
        case .river: "Flat river stone"
        case .loaf: "Loaf-shaped stone"
        case .round: "Round stone"
        case .wedge: "Wedge-shaped stone"
        case .long: "Long stone"
        }
    }
}
