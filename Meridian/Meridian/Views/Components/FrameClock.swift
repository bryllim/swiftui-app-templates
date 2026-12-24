import UIKit

/// Calls back once for every frame while it runs, outside SwiftUI's own updates.
///
/// A `TimelineView` would tick in the middle of one, and what a tick changes would have SwiftUI update again
/// in the same frame.
@MainActor
final class FrameClock {
    private var link: CADisplayLink?
    private var last: CFTimeInterval?
    private var onFrame: ((Double) -> Void)?

    /// Starts, or goes on with something else to call.
    /// - Parameter onFrame: Told how many seconds have gone by since it was last called.
    func run(_ onFrame: @escaping (Double) -> Void) {
        self.onFrame = onFrame
        guard link == nil else { return }
        let next = CADisplayLink(target: Relay(self), selector: #selector(Relay.tick))
        next.add(to: .main, forMode: .common)
        link = next
    }

    func stop() {
        link?.invalidate()
        (link, last, onFrame) = (nil, nil, nil)
    }

    private func tick(_ link: CADisplayLink) {
        let seconds = last.map { min(link.timestamp - $0, 0.1) } ?? link.duration
        last = link.timestamp
        onFrame?(seconds)
    }

    /// A display link keeps hold of what it calls. This keeps it from holding the clock.
    @MainActor
    private final class Relay: NSObject {
        private weak var clock: FrameClock?

        init(_ clock: FrameClock) { self.clock = clock }

        @objc func tick(_ link: CADisplayLink) {
            if let clock { clock.tick(link) } else { link.invalidate() }
        }
    }
}
