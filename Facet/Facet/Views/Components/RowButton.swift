import SwiftUI

/// A button as wide as the screen. A plain one is pressed by any touch that ends on it, and on something this wide that
/// includes a swipe from one side to the other, which was never meant as a tap.
struct RowButton<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: Label

    @State private var guarded = SwipeGuard()

    var body: some View {
        Button { guarded.tap(action) } label: { label }
            .buttonStyle(PressStyle())
            .onSidewaysDrag(alongside: true) { _ in guarded.began() } ended: { _ in guarded.ended() }
    }
}

/// Remembers that the finger has moved sideways, until the touch is well over.
///
/// A class, so that every closure made from a view sees the same one, however long ago it was made, and so that
/// nothing is drawn again when it changes.
@MainActor
final class SwipeGuard {
    private(set) var isSwiping = false
    private let pause: Duration
    private var release: Task<Void, Never>?

    init(pause: Duration = .milliseconds(120)) { self.pause = pause }

    func began() {
        release?.cancel()
        isSwiping = true
    }

    /// The button may be told that the finger has lifted before or after this, so it holds on for a moment.
    func ended() {
        release?.cancel()
        release = Task { [weak self, pause] in
            try? await Task.sleep(for: pause)
            if !Task.isCancelled { self?.isSwiping = false }
        }
    }

    func tap(_ action: () -> Void) {
        if !isSwiping { action() }
    }
}
