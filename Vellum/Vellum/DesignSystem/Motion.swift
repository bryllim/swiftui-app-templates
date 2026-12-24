import SwiftUI

/// Four ways to move. None of them bounce enough to notice.
enum Motion {
    /// A press, a toggle.
    static let quick = Animation.spring(response: 0.26, dampingFraction: 0.90)
    /// Sheets, pages and layout coming to rest.
    static let settle = Animation.spring(response: 0.46, dampingFraction: 0.90)
    /// The glass following a finger, or finding its place.
    static let glass = Animation.spring(response: 0.42, dampingFraction: 0.80)
    /// Light changing colour. Slow enough that nobody sees it start.
    static let light = Animation.easeInOut(duration: 1.1)

    /// Reduce Motion keeps the change and drops the journey.
    static func calmed(_ animation: Animation, _ reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : animation
    }
}

/// Runs a change inside a named animation, honouring Reduce Motion.
struct Mover {
    var reduceMotion: Bool

    @MainActor
    func callAsFunction(_ animation: Animation, _ change: () -> Void) {
        withAnimation(Motion.calmed(animation, reduceMotion), change)
    }
}

extension EnvironmentValues {
    var move: Mover { Mover(reduceMotion: accessibilityReduceMotion) }
}

private struct Haze: ViewModifier {
    var amount: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.opacity(1 - amount).blur(radius: reduceMotion ? 0 : amount * 10)
    }
}

extension AnyTransition {
    /// Out of focus and gone, or the other way round. Used wherever words replace words.
    static var haze: AnyTransition { .modifier(active: Haze(amount: 1), identity: Haze(amount: 0)) }
}
