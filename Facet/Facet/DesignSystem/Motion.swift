import SwiftUI

/// The app's motion vocabulary. Each has one job, so screens agree on how things move.
enum Motion {
    /// Controls answering a touch.
    static let tap = Animation.spring(response: 0.26, dampingFraction: 0.9)
    /// A word turning over, and things coming to rest.
    static let settle = Animation.spring(response: 0.46, dampingFraction: 0.92)
    /// Whole screens and stones changing places.
    static let travel = Animation.spring(response: 0.55, dampingFraction: 0.94)
    /// Light moving from one face to the next.
    static let light = Animation.easeInOut(duration: 0.42)
    /// Text and numbers coming into focus.
    static let focus = Animation.easeOut(duration: 0.34)
    /// Stands in for any of the above when Reduce Motion is on.
    static let still = Animation.easeInOut(duration: 0.18)
}

extension EnvironmentValues {
    /// Returns the animation, or a short crossfade when Reduce Motion is on.
    func motion(_ animation: Animation) -> Animation {
        accessibilityReduceMotion ? Motion.still : animation
    }
}

/// Something out of focus and not yet there.
private struct Blurred: ViewModifier {
    var amount: Double

    func body(content: Content) -> some View {
        content.opacity(1 - amount).blur(radius: amount * 14)
    }
}

extension AnyTransition {
    static var focus: AnyTransition { .modifier(active: Blurred(amount: 1), identity: Blurred(amount: 0)) }
}
