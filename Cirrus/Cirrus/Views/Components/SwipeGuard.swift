import Foundation

/// Knows whether a finger has just been swiping, so that lifting it off a button is not taken for a tap.
///
/// A class, because closures made before a swipe have to see what happened during it.
@MainActor
final class SwipeGuard {
    private var isSwiping = false
    private var lifted: ContinuousClock.Instant?

    /// The button hears of the finger lifting a little before or after the swipe does.
    static let settles: Duration = .milliseconds(300)

    func moved() { isSwiping = true }

    func ended(at now: ContinuousClock.Instant = .now) {
        isSwiping = false
        lifted = now
    }

    func allowsTap(at now: ContinuousClock.Instant = .now) -> Bool {
        !isSwiping && (lifted.map { $0.duration(to: now) > Self.settles } ?? true)
    }
}
