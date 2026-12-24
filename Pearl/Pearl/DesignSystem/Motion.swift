import SwiftUI

/// The app's movements, each with one job. All of them settle without a bounce worth noticing.
enum Motion: Sendable {
    /// The pearl's light, and light on the page, moving round.
    case light
    /// Lines and gauges drawing themselves.
    case draw
    /// Direct answers to a touch: presses, selections, toggles.
    case touch
    /// Sheets, notices and anything that slides over the page.
    case surface
    /// Digits rolling to a new amount.
    case count

    var animation: Animation {
        switch self {
        case .light: .spring(response: 1.1, dampingFraction: 0.95)
        case .draw: .spring(response: 1.0, dampingFraction: 1)
        case .touch: .spring(response: 0.28, dampingFraction: 0.9)
        case .surface: .spring(response: 0.42, dampingFraction: 0.92)
        case .count: .spring(response: 0.38, dampingFraction: 0.95)
        }
    }

    /// With Reduce Motion on, everything becomes the same short fade-like ease.
    func animation(reduced: Bool) -> Animation {
        reduced ? .easeOut(duration: 0.15) : animation
    }
}

private struct MotionModifier<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let motion: Motion
    let value: Value

    func body(content: Content) -> some View {
        content.animation(motion.animation(reduced: reduceMotion), value: value)
    }
}

extension View {
    func motion(_ motion: Motion, value: some Equatable) -> some View {
        modifier(MotionModifier(motion: motion, value: value))
    }
}

private struct Blurred: ViewModifier {
    let isAway: Bool

    func body(content: Content) -> some View {
        content.opacity(isAway ? 0 : 1).blur(radius: isAway ? 8 : 0)
    }
}

extension AnyTransition {
    /// One thing replacing another in the same place.
    @MainActor static let blurred = AnyTransition.modifier(active: Blurred(isAway: true), identity: Blurred(isAway: false))
}

/// When the app taps back.
enum Haptic {
    /// Moving across days or choices.
    static let tick = SensoryFeedback.selection
    /// A key or toggle going down, or the pearl being touched.
    static let key = SensoryFeedback.impact(flexibility: .soft, intensity: 0.5)
    /// Something was saved.
    static let saved = SensoryFeedback.success
}

/// Distances used throughout.
enum Space {
    /// Page edge.
    static let edge: CGFloat = 24
    static let section: CGFloat = 44
    static let row: CGFloat = 14
    /// Smallest comfortable touch target.
    static let target: CGFloat = 44
}
