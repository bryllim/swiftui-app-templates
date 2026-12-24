import SwiftUI

/// How things move here: with some weight, and without bouncing.
enum Motion {
    /// A record going from one place to another.
    static let carry = Animation.spring(response: 0.56, dampingFraction: 0.90)
    /// The shelf settling on the nearest record.
    static let settle = Animation.spring(response: 0.42, dampingFraction: 0.92)
    static let fade = Animation.easeOut(duration: 0.24)
    static let press = Animation.spring(response: 0.26, dampingFraction: 0.86)
}

extension EnvironmentValues {
    /// The animation to use, or a plain crossfade when motion is reduced.
    func motion(_ animation: Animation) -> Animation { accessibilityReduceMotion ? .easeInOut(duration: 0.2) : animation }
}

/// Fades something over one part of a longer movement. Animating the opacity itself would spread the fade
/// over all of it, and what is leaving would overlap what is arriving.
private struct FadeDuring: ViewModifier, Animatable {
    var progress: Double
    var from: Double
    var to: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View { content.opacity(min(max((progress - from) / (to - from), 0), 1)) }
}

extension View {
    /// Appears while `progress` goes from the first number to the second. Give the larger first to disappear instead.
    func fade(_ progress: Double, from: Double, to: Double) -> some View { modifier(FadeDuring(progress: progress, from: from, to: to)) }
}

/// Words and numbers change by losing focus and finding it again.
private struct BlurFade: ViewModifier {
    var amount: Double
    func body(content: Content) -> some View { content.opacity(1 - amount).blur(radius: amount * 9) }
}

extension AnyTransition {
    static var blurFade: AnyTransition { .modifier(active: BlurFade(amount: 1), identity: BlurFade(amount: 0)) }
}
