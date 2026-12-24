import SwiftUI
import UIKit

/// Knows whether the touch in progress has had a second finger in it, so that a pinch over the sheets is never
/// also a tap on one.
///
/// The pinch gesture can't answer this. It ends when the first finger lifts, and the button under the other
/// finger fires after that. It also never begins for two fingers that don't move.
@MainActor
final class Fingers {
    private var wereTwo = false
    private var clearing: Task<Void, Never>?

    /// - Parameter down: How many fingers are on the screen now, the new one included.
    func began(down: Int) {
        clearing?.cancel()
        wereTwo = down > 1
    }

    /// The answer outlasts the last finger a little, because buttons may act just after it lifts. Then it's
    /// dropped, or it would turn away VoiceOver, which presses buttons without touching the screen.
    func lifted(down: Int) {
        guard down == 0, wereTwo else { return }
        clearing?.cancel()
        clearing = Task {
            guard (try? await Task.sleep(for: .milliseconds(300))) != nil else { return }
            wereTwo = false
        }
    }

    /// Does what a tap should do, unless it was part of a two-finger touch.
    func tap(_ action: () -> Void) {
        if !wereTwo { action() }
    }
}

/// Counts fingers for `Fingers` without taking part in any gesture. SwiftUI can't see single touches.
struct FingerCounter: UIViewRepresentable {
    let fingers: Fingers

    func makeUIView(context: Context) -> CounterView { CounterView(fingers) }
    func updateUIView(_ view: CounterView, context: Context) {}

    /// Listens on the window, where every touch passes, for as long as it's in one.
    final class CounterView: UIView {
        private let recognizer: Recognizer

        init(_ fingers: Fingers) {
            recognizer = Recognizer(fingers)
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func willMove(toWindow newWindow: UIWindow?) {
            super.willMove(toWindow: newWindow)
            recognizer.view?.removeGestureRecognizer(recognizer)
            newWindow?.addGestureRecognizer(recognizer)
        }
    }

    final class Recognizer: UIGestureRecognizer {
        private let fingers: Fingers

        init(_ fingers: Fingers) {
            self.fingers = fingers
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesEnded = false
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { fingers.began(down: down(event)) }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lift(event) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lift(event) }

        // It must neither stop another gesture nor be stopped by one, or it would lose count.
        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

        private func lift(_ event: UIEvent) {
            let left = down(event)
            fingers.lifted(down: left)
            // Failing is how a recognizer says it's ready for the next touch.
            if left == 0 { state = .failed }
        }

        private func down(_ event: UIEvent) -> Int {
            (event.allTouches ?? []).count { $0.window === view && $0.phase != .ended && $0.phase != .cancelled }
        }
    }
}
