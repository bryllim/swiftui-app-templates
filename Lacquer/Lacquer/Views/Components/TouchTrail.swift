import SwiftUI

/// Remembers whether the finger on the screen has gone sideways. If it has, it was swiping, and whatever it is lifted from has
/// not been tapped. A button can't tell: all it knows is that the finger is still inside it.
@MainActor
final class TouchTrail {
    static let shared = TouchTrail()
    /// How far to the side a tap may slip.
    static let slack: CGFloat = 12

    private(set) var isSwipe = false
    private var start: CGPoint?
    private var count = 0

    func began(at point: CGPoint) {
        count += 1
        (start, isSwipe) = (point, false)
    }

    func moved(to point: CGPoint) {
        if let start, abs(point.x - start.x) > Self.slack { isSwipe = true }
    }

    /// Kept a moment longer, until buttons have heard that the finger is up.
    func ended() {
        let mine = count
        start = nil
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            if mine == count { isSwipe = false }
        }
    }

    func tap(_ action: () -> Void) { if !isSwipe { action() } }
}

extension View {
    /// Goes on the root view once, and follows every touch in its window for `TouchTrail`.
    func followsTouches() -> some View {
        #if os(iOS)
        background { TouchFollower().allowsHitTesting(false).accessibilityHidden(true) }
        #else
        self
        #endif
    }
}

#if os(iOS)
import UIKit.UIGestureRecognizerSubclass

private struct TouchFollower: UIViewRepresentable {
    func makeUIView(context: Context) -> Anchor { Anchor() }
    func updateUIView(_ view: Anchor, context: Context) {}

    /// Only here to find the window.
    final class Anchor: UIView {
        private let listener = TouchListener()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            listener.view?.removeGestureRecognizer(listener)
            window?.addGestureRecognizer(listener)
        }
    }
}

/// Hears every touch and never claims one, so nothing else on screen behaves differently for its being there.
final class TouchListener: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private var finger: UITouch?

    init() {
        super.init(target: nil, action: nil)
        (cancelsTouchesInView, delaysTouchesEnded, delegate) = (false, false, self)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard finger == nil, let first = touches.first else { return }
        finger = first
        TouchTrail.shared.began(at: first.location(in: view))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        if let finger, touches.contains(finger) { TouchTrail.shared.moved(to: finger.location(in: view)) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lifted(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lifted(touches) }

    private func lifted(_ touches: Set<UITouch>) {
        guard let finger, touches.contains(finger) else { return }
        self.finger = nil
        TouchTrail.shared.ended()
        state = .failed
    }

    override func reset() { finger = nil }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
#endif
