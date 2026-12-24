import SwiftUI
import UIKit

/// Lays the `TouchTrail`: follows the first finger anywhere in the window, and never takes a touch from anything else.
struct TouchSensor: UIViewRepresentable {
    func makeUIView(context: Context) -> Probe { Probe(frame: .zero) }
    func updateUIView(_ probe: Probe, context: Context) {}

    static func dismantleUIView(_ probe: Probe, coordinator: ()) { probe.follower.view?.removeGestureRecognizer(probe.follower) }

    final class Probe: UIView {
        fileprivate let follower = Follower(target: nil, action: nil)

        override func didMoveToWindow() {
            super.didMoveToWindow()
            isUserInteractionEnabled = false
            follower.view?.removeGestureRecognizer(follower)
            window?.addGestureRecognizer(follower)
        }
    }

    final class Follower: UIGestureRecognizer, UIGestureRecognizerDelegate {
        private var finger: UITouch?

        override init(target: Any?, action: Selector?) {
            super.init(target: target, action: action)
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

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { end(touches) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { end(touches) }

        private func end(_ touches: Set<UITouch>) {
            guard let finger, touches.contains(finger) else { return }
            TouchTrail.shared.ended()
            state = .failed
        }

        override func reset() {
            super.reset()
            finger = nil
        }

        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
