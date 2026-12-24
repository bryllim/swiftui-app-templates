import SwiftUI

/// Where a drag has got to.
struct RecordDrag {
    /// How far it has moved since it began.
    var moved: CGSize
    /// Where that would end up if the finger let go now.
    var predicted: CGSize
}

extension View {
    /// A drag that starts only when the finger sets off sideways or, if `canPullDown` says so, straight down.
    /// Any other swipe that begins on the view belongs to the page and scrolls it.
    func onRecordPan(canPullDown: @escaping () -> Bool = { false }, changed: @escaping (RecordDrag) -> Void, ended: @escaping (RecordDrag) -> Void) -> some View {
        modifier(RecordPanModifier(canPullDown: canPullDown, changed: changed, ended: ended))
    }
}

private struct RecordPanModifier: ViewModifier {
    let canPullDown: () -> Bool
    let changed: (RecordDrag) -> Void
    let ended: (RecordDrag) -> Void
    /// Gesture state, because a scroll view can take a drag over without it ever ending.
    @GestureState private var isTaken: Bool?

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 18, *) {
            content.gesture(Pan(canPullDown: canPullDown, changed: changed, ended: ended))
        } else {
            content.simultaneousGesture(fallback)
        }
        #else
        content.simultaneousGesture(fallback)
        #endif
    }

    /// iOS 17 has no way for a SwiftUI gesture to turn a touch down. Waiting longer than the scroll view
    /// does leaves it all but the hardest vertical flicks.
    private var fallback: some Gesture {
        // Global, because the view may be moving with the finger, and measured against itself a drag comes out at half its length.
        DragGesture(minimumDistance: 14, coordinateSpace: .global)
            .updating($isTaken) { value, isTaken, _ in isTaken = isTaken ?? takes(value.translation) }
            .onChanged { if isTaken ?? takes($0.translation) { changed(Self.drag($0)) } }
            .onEnded { if isTaken ?? takes($0.translation) { ended(Self.drag($0)) } }
    }

    private func takes(_ moved: CGSize) -> Bool { abs(moved.width) > abs(moved.height) || (moved.height > 0 && canPullDown()) }
    private static func drag(_ value: DragGesture.Value) -> RecordDrag { RecordDrag(moved: value.translation, predicted: value.predictedEndTranslation) }
}

#if os(iOS)
@available(iOS 18, *)
private struct Pan: UIGestureRecognizerRepresentable {
    let canPullDown: () -> Bool
    let changed: (RecordDrag) -> Void
    let ended: (RecordDrag) -> Void

    final class Gate: NSObject, UIGestureRecognizerDelegate {
        var canPullDown: () -> Bool = { false }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y) || (velocity.y > 0 && canPullDown())
        }

        /// The page waits to hear whether this wants the touch, which it says as soon as the finger moves.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer && other.view is UIScrollView
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Gate { Gate() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        context.coordinator.canPullDown = canPullDown
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) { context.coordinator.canPullDown = canPullDown }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let moved = context.converter.translation(in: .global) ?? .zero, speed = context.converter.velocity(in: .global) ?? .zero
        let drag = RecordDrag(moved: CGSize(width: moved.x, height: moved.y), predicted: CGSize(width: moved.x + speed.x * 0.25, height: moved.y + speed.y * 0.25))
        switch pan.state {
        case .began, .changed: changed(drag)
        case .ended: ended(drag)
        // Taken away by the system: put everything back where it was.
        case .cancelled, .failed: ended(RecordDrag(moved: .zero, predicted: .zero))
        default: break
        }
    }
}
#endif
