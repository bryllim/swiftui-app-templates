import SwiftUI

/// The app's motion, by job. Nothing overshoots by more than a hair.
enum Motion {
    /// Controls answering a touch.
    static let tap = Animation.spring(response: 0.26, dampingFraction: 0.9)
    /// Things coming to rest: sheets, rows, the ruler at the foot.
    static let settle = Animation.spring(response: 0.44, dampingFraction: 0.9)
    /// Whole screens.
    static let travel = Animation.spring(response: 0.52, dampingFraction: 0.94)
    static let fade = Animation.easeOut(duration: 0.35)
    /// Stands in for any of the above when Reduce Motion is on.
    static let still = Animation.easeInOut(duration: 0.18)
}

extension EnvironmentValues {
    /// The animation, or a short cross-fade when Reduce Motion is on.
    func motion(_ animation: Animation) -> Animation { accessibilityReduceMotion ? Motion.still : animation }
}

private struct BlurFade: ViewModifier {
    var amount: Double

    func body(content: Content) -> some View {
        content.opacity(1 - amount).blur(radius: amount * 10)
    }
}

extension AnyTransition {
    /// Screens and changing words come into focus instead of sliding past each other.
    static var blurFade: AnyTransition { .modifier(active: BlurFade(amount: 1), identity: BlurFade(amount: 0)) }
}
