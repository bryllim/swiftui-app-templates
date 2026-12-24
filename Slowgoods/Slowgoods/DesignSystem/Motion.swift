import SwiftUI

/// The app's movements, named by what they are for. Nothing overshoots: these are heavy things.
enum Motion {
    /// A control answering a finger.
    static let press = Animation.spring(duration: 0.2, bounce: 0)
    /// A small thing changing state: a tick, a count, an underline.
    static let nudge = Animation.spring(duration: 0.36, bounce: 0.04)
    /// Rows closing up, pages arriving.
    static let settle = Animation.spring(duration: 0.55, bounce: 0)
    /// An object crossing the screen from the shop to its own page and back.
    static let travel = Animation.spring(duration: 0.78, bounce: 0.04)
    /// The steel ball rolling to a stop.
    static let roll = Animation.timingCurve(0.12, 0.62, 0.18, 1, duration: 2.2)
    /// One picture taking the place of another, and what everything becomes under Reduce Motion.
    static let fade = Animation.easeInOut(duration: 0.28)
}

/// Read with `@Environment(\.motion)`, then `withAnimation(motion(Motion.travel)) { }`.
/// Gives back the movement asked for, or a short fade when Reduce Motion is on.
struct MotionPreference: Sendable {
    let isReduced: Bool

    func callAsFunction(_ animation: Animation) -> Animation { isReduced ? Motion.fade : animation }
}

extension EnvironmentValues {
    var motion: MotionPreference { MotionPreference(isReduced: accessibilityReduceMotion) }
}

/// Words that replace other words: the old go out of focus as the new come into it.
struct BlurFade: ViewModifier {
    let isAway: Bool

    func body(content: Content) -> some View {
        content.blur(radius: isAway ? 8 : 0).opacity(isAway ? 0 : 1)
    }
}

extension AnyTransition {
    static var blurFade: AnyTransition { .modifier(active: BlurFade(isAway: true), identity: BlurFade(isAway: false)) }
}
