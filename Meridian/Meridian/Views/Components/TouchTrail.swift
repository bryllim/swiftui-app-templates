import SwiftUI

/// Where the finger on the screen has been. One that has gone sideways was swiping, so whatever it is lifted
/// from has not been tapped. A button cannot tell by itself: all it knows is that the finger is still on it.
@MainActor
final class TouchTrail {
    static let shared = TouchTrail()

    /// How far to the side a tap may slip.
    static let slack: CGFloat = 12

    private(set) var isSideways = false
    private var start: CGPoint?
    private var touches = 0

    func began(at place: CGPoint) {
        touches += 1
        (start, isSideways) = (place, false)
    }

    func moved(to place: CGPoint) {
        if let start, abs(place.x - start.x) > Self.slack { isSideways = true }
    }

    /// Does what a tap does, if this was one.
    func tap(_ action: () -> Void) { if !isSideways { action() } }

    /// The trail is kept until the buttons have had their turn.
    func ended() {
        let touch = touches
        start = nil
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            if touches == touch { isSideways = false }
        }
    }
}

extension View {
    /// A tap by a finger that has not been swiping.
    func onStillTap(perform action: @escaping () -> Void) -> some View {
        onTapGesture { TouchTrail.shared.tap(action) }
    }
}
