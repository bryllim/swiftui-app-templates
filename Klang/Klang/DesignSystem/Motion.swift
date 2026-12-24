import SwiftUI

/// How things move. Short, fluid, and at rest almost at once: springs at or near critical damping, and text that
/// changes by blurring out and in. Read it from the environment so Reduce Motion is handled once.
struct Motion: Sendable {
    /// Screens and large shared elements.
    let move: Animation?
    /// A control under a finger.
    let press: Animation?
    /// A wheel or sheet coming to rest.
    let settle: Animation?
    /// Text and numbers replacing each other.
    let swap: Animation?
    /// Metal taking heat, and gauges rising to their reading.
    let warm: Animation?
    /// Metal losing it, which takes longer.
    let cool: Animation?
    let isReduced: Bool

    static let full = Motion(
        move: .spring(response: 0.52, dampingFraction: 0.92),
        press: .spring(response: 0.2, dampingFraction: 1),
        settle: .spring(response: 0.34, dampingFraction: 0.86),
        swap: .smooth(duration: 0.32),
        warm: .timingCurve(0.16, 0.8, 0.24, 1, duration: 1.15),
        cool: .timingCurve(0.3, 0.1, 0.4, 1, duration: 5),
        isReduced: false
    )

    /// Nothing travels. State changes cross-fade quickly or simply happen.
    static let reduced = Motion(
        move: .easeOut(duration: 0.18), press: nil, settle: .easeOut(duration: 0.12), swap: .easeOut(duration: 0.18),
        warm: nil, cool: nil, isReduced: true
    )

    /// Replaces one piece of text with another. A plain fade when motion is reduced.
    var replacement: AnyTransition { isReduced ? .opacity : .opacity.combined(with: .modifier(active: Blur(radius: 9), identity: Blur(radius: 0))) }

    /// One face of large figures giving way to another. The old one is all but gone before the new one is there, so
    /// two numbers never lie on top of each other.
    var handover: AnyTransition {
        guard !isReduced else { return .opacity }
        return .asymmetric(insertion: replacement.animation(.smooth(duration: 0.36).delay(0.16)),
                           removal: replacement.animation(.easeOut(duration: 0.18)))
    }
}

private struct Blur: ViewModifier {
    let radius: CGFloat
    func body(content: Content) -> some View { content.blur(radius: radius) }
}

extension EnvironmentValues {
    var motion: Motion { accessibilityReduceMotion ? .reduced : .full }
}
