import SwiftUI

/// The app's motion vocabulary. Each has one job, so screens agree on how things move.
enum Motion {
    /// Controls answering a touch.
    static let tap = Animation.spring(response: 0.26, dampingFraction: 0.88)
    /// Rings appearing behind the finger that asks for them.
    static let follow = Animation.interactiveSpring(response: 0.22, dampingFraction: 0.92)
    /// Words coming and going, and whole screens.
    static let settle = Animation.spring(response: 0.46, dampingFraction: 0.94)
    /// Sand being smoothed over, or every ring coming back.
    static let sweep = Animation.timingCurve(0.5, 0, 0.15, 1, duration: 1.1)
    /// The rings that showed the length going back to smooth sand, before the first groove is cut.
    static let clear = Animation.timingCurve(0.4, 0, 0.25, 1, duration: 0.6)
    /// A stone changing how it looks.
    static let weather = Animation.easeInOut(duration: 0.7)
    /// The light that crosses the garden once when a session is done.
    static let crossing = Animation.timingCurve(0.35, 0, 0.45, 1, duration: crossingDuration)
    static let crossingDuration = 2.4
    /// How long the stone is held to end a session.
    static let hold = Animation.linear(duration: holdDuration)
    static let holdDuration = 1.2
    /// Stands in for any of the above when Reduce Motion is on.
    static let still = Animation.easeInOut(duration: 0.2)
}

extension EnvironmentValues {
    /// The animation, or a short cross-fade when Reduce Motion is on.
    func motion(_ animation: Animation) -> Animation {
        accessibilityReduceMotion ? Motion.still : animation
    }
}

/// Screens and words come into focus rather than sliding past each other.
private struct BlurFade: ViewModifier {
    var amount: Double

    func body(content: Content) -> some View {
        content.opacity(1 - amount).blur(radius: amount * 10)
    }
}

extension AnyTransition {
    static var blurFade: AnyTransition { .modifier(active: BlurFade(amount: 1), identity: BlurFade(amount: 0)) }
}
