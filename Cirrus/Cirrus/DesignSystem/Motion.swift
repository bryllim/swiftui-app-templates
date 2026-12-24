import SwiftUI

/// How things move. Each has one job.
enum Motion {
    /// The ruler running on after the finger lets go.
    static let coast = Animation.timingCurve(0.12, 0.72, 0.24, 1, duration: 0.95)
    /// Travelling back to now, through all the light in between.
    static let travel = Animation.timingCurve(0.45, 0.05, 0.15, 1, duration: 1.5)
    /// Words changing.
    static let words = Animation.easeInOut(duration: 0.24)
    /// Controls answering a touch.
    static let tap = Animation.spring(response: 0.26, dampingFraction: 0.86)
    static let settle = Animation.spring(response: 0.45, dampingFraction: 0.9)
    /// Clouds forming and thinning.
    static let weather = Animation.easeInOut(duration: 0.9)
    /// Stands in for any of the above when Reduce Motion is on.
    static let still = Animation.easeInOut(duration: 0.18)
}

extension EnvironmentValues {
    func motion(_ animation: Animation) -> Animation { accessibilityReduceMotion ? Motion.still : animation }
}

/// Words come into focus instead of sliding past each other.
private struct Focus: ViewModifier {
    var away: Double

    func body(content: Content) -> some View { content.opacity(1 - away).blur(radius: away * 7) }
}

extension AnyTransition {
    static var focus: AnyTransition { .modifier(active: Focus(away: 1), identity: Focus(away: 0)) }
}

enum Metrics {
    static let margin: CGFloat = 24
    static let target: CGFloat = 44
    /// Width of one hour on the ruler.
    static let hour: CGFloat = 34
}
