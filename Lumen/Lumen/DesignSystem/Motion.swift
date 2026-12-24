import SwiftUI

/// The app's motion vocabulary. Each has one job, so screens agree on how things move.
enum Motion {
    /// Light filling a disc under a finger. Close to linear, because the finger is the
    /// clock, with a little ease so it catches rather than starts.
    static let kindle = Animation.timingCurve(0.35, 0.1, 0.6, 1, duration: kindleDuration)
    static let kindleDuration = 0.8
    /// Light draining away when the finger lifts early, or when it is put out.
    static let fade = Animation.easeOut(duration: 0.45)
    /// The moment a light catches.
    static let catching = Animation.easeOut(duration: 0.12)
    /// Brightness settling afterwards.
    static let afterglow = Animation.easeOut(duration: 0.9)
    /// The room answering, a beat behind.
    static let ambient = Animation.easeInOut(duration: 1.1)
    /// A skeleton coming up out of the dark when a screen is slow to load.
    static let dusk = Animation.easeInOut(duration: 0.7)
    /// Light chasing a finger.
    static let follow = Animation.interactiveSpring(response: 0.28, dampingFraction: 0.86)
    /// Controls answering a touch.
    static let tap = Animation.spring(response: 0.26, dampingFraction: 0.86)
    /// Things coming to rest: pages, sheets, rows.
    static let settle = Animation.spring(response: settleDuration, dampingFraction: 0.88)
    static let settleDuration = 0.42
    /// Whole screens, and the discs dropping into the list.
    static let travel = Animation.spring(response: 0.52, dampingFraction: 0.9)
    /// A lit thing at rest.
    static let breath = Animation.easeInOut(duration: 3.6).repeatForever(autoreverses: true)
    /// Stands in for any of the above when Reduce Motion is on.
    static let still = Animation.easeInOut(duration: 0.18)
}

extension EnvironmentValues {
    /// Returns the animation, or a short cross-fade when Reduce Motion is on.
    func motion(_ animation: Animation) -> Animation {
        accessibilityReduceMotion ? Motion.still : animation
    }
}
