import SwiftUI

/// Where a sideways drag has got to, in the space of the view it is attached to.
struct SidewaysDrag {
    var location: CGPoint
    /// How far it has moved to the right since it began.
    var distance: CGFloat
    /// Where that distance would end up if the finger let go now.
    var predictedDistance: CGFloat
}

extension View {
    /// A drag that only ever starts when the finger sets off sideways. A vertical swipe that begins on
    /// the view, however fast, belongs to the page and scrolls it.
    func onSidewaysDrag(_ changed: @escaping (SidewaysDrag) -> Void, ended: @escaping (SidewaysDrag) -> Void = { _ in }) -> some View {
        modifier(SidewaysDragModifier(changed: changed, ended: ended))
    }
}

private struct SidewaysDragModifier: ViewModifier {
    let changed: (SidewaysDrag) -> Void
    let ended: (SidewaysDrag) -> Void
    /// Gesture state, because a scroll view can take a drag over without it ever ending.
    @GestureState private var isSideways: Bool?
    /// The newest value of a drag that has not been told it is over.
    @State private var unfinished: SidewaysDrag?

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.gesture(SidewaysPan(changed: changed, ended: ended))
        } else {
            content.simultaneousGesture(fallback).onChange(of: isSideways) { _, now in
                if now == nil, let unfinished { finish(unfinished) }
            }
        }
    }

    /// iOS 17 has no way for a SwiftUI gesture to turn a touch down. Waiting longer than the scroll view
    /// does leaves it all but the hardest vertical flicks.
    private var fallback: some Gesture {
        DragGesture(minimumDistance: 16)
            .updating($isSideways) { value, isSideways, _ in isSideways = isSideways ?? Self.isSideways(value) }
            .onChanged { value in
                guard isSideways ?? Self.isSideways(value) else { return }
                unfinished = Self.drag(value)
                changed(Self.drag(value))
            }
            .onEnded { if unfinished != nil { finish(Self.drag($0)) } }
    }

    private func finish(_ drag: SidewaysDrag) {
        unfinished = nil
        ended(drag)
    }

    nonisolated private static func isSideways(_ value: DragGesture.Value) -> Bool {
        abs(value.translation.width) > abs(value.translation.height)
    }

    private static func drag(_ value: DragGesture.Value) -> SidewaysDrag {
        SidewaysDrag(location: value.location, distance: value.translation.width, predictedDistance: value.predictedEndTranslation.width)
    }
}

@available(iOS 18, *)
private struct SidewaysPan: UIGestureRecognizerRepresentable {
    let changed: (SidewaysDrag) -> Void
    let ended: (SidewaysDrag) -> Void

    /// Holds what to call as of the last update. The recognizer outlives many values of this struct, and one kept from
    /// before a drag would report to a view that no longer exists.
    @MainActor
    final class Gate: NSObject, UIGestureRecognizerDelegate {
        var changed: (SidewaysDrag) -> Void = { _ in }
        var ended: (SidewaysDrag) -> Void = { _ in }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Gate { Gate() }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        (context.coordinator.changed, context.coordinator.ended) = (changed, ended)
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        (context.coordinator.changed, context.coordinator.ended) = (changed, ended)
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let distance = context.converter.localTranslation?.x ?? 0
        let speed = context.converter.localVelocity?.x ?? 0
        let drag = SidewaysDrag(location: context.converter.localLocation, distance: distance, predictedDistance: distance + speed * 0.25)
        switch pan.state {
        case .began, .changed: context.coordinator.changed(drag)
        case .ended, .cancelled, .failed: context.coordinator.ended(drag)
        default: break
        }
    }
}
