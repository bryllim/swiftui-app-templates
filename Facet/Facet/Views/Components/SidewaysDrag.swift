import SwiftUI

/// Where a sideways drag has got to, in the space of the view it is attached to.
struct SidewaysDrag {
    var location: CGPoint
    /// How far it has moved to the right since it began.
    var distance: CGFloat
    /// Where that distance would end up if the finger let go now.
    var predictedDistance: CGFloat

    /// Whether a finger that set off this way, from this far in, is one to follow.
    static func isWanted(_ direction: CGSize, from start: CGFloat, edge: CGFloat?) -> Bool {
        guard abs(direction.width) > abs(direction.height) else { return false }
        guard let edge else { return true }
        return direction.width > 0 && start <= edge
    }
}

extension View {
    /// A drag that only ever starts when the finger sets off sideways. A vertical swipe that begins on
    /// the view, however fast, belongs to the page and scrolls it.
    ///
    /// `ended` is given where the drag finished. Use that, and not what the view knew when the closure was made.
    /// - Parameters:
    ///   - alongside: also follows a touch that something inside the view, such as a button, is following.
    ///   - edge: when set, only a drag to the right that starts within this distance of the left side counts.
    func onSidewaysDrag(alongside: Bool = false, edge: CGFloat? = nil, _ changed: @escaping (SidewaysDrag) -> Void,
                        ended: @escaping (SidewaysDrag) -> Void = { _ in }) -> some View {
        modifier(SidewaysDragModifier(alongside: alongside, edge: edge, changed: changed, ended: ended))
    }
}

private struct SidewaysDragModifier: ViewModifier {
    let alongside: Bool
    let edge: CGFloat?
    let changed: (SidewaysDrag) -> Void
    let ended: (SidewaysDrag) -> Void
    /// Gesture state, because a scroll view can take a drag over without it ever ending.
    @GestureState private var isSideways: Bool?

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.gesture(SidewaysPan(alongside: alongside, edge: edge, changed: changed, ended: ended))
        } else {
            content.simultaneousGesture(fallback)
        }
    }

    /// iOS 17 has no way for a SwiftUI gesture to turn a touch down. Waiting longer than the scroll view
    /// does leaves it all but the hardest vertical flicks.
    private var fallback: some Gesture {
        DragGesture(minimumDistance: 16)
            .updating($isSideways) { value, isSideways, _ in isSideways = isSideways ?? isWanted(value) }
            .onChanged { if isSideways ?? isWanted($0) { changed(Self.drag($0)) } }
            .onEnded { if isSideways ?? isWanted($0) { ended(Self.drag($0)) } }
    }

    nonisolated private func isWanted(_ value: DragGesture.Value) -> Bool {
        SidewaysDrag.isWanted(value.translation, from: value.startLocation.x, edge: edge)
    }

    private static func drag(_ value: DragGesture.Value) -> SidewaysDrag {
        SidewaysDrag(location: value.location, distance: value.translation.width, predictedDistance: value.predictedEndTranslation.width)
    }
}

@available(iOS 18, *)
private struct SidewaysPan: UIGestureRecognizerRepresentable {
    let alongside: Bool
    let edge: CGFloat?
    let changed: (SidewaysDrag) -> Void
    let ended: (SidewaysDrag) -> Void

    final class Gate: NSObject, UIGestureRecognizerDelegate {
        let alongside: Bool
        let edge: CGFloat?
        let converter: CoordinateSpaceConverter

        init(alongside: Bool, edge: CGFloat?, converter: CoordinateSpaceConverter) {
            self.alongside = alongside
            self.edge = edge
            self.converter = converter
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { alongside }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            let start = converter.localLocation.x - pan.translation(in: pan.view).x
            return SidewaysDrag.isWanted(CGSize(width: velocity.x, height: velocity.y), from: start, edge: edge)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Gate {
        Gate(alongside: alongside, edge: edge, converter: converter)
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        pan.cancelsTouchesInView = !alongside
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let distance = context.converter.localTranslation?.x ?? 0
        let speed = context.converter.localVelocity?.x ?? 0
        let drag = SidewaysDrag(location: context.converter.localLocation, distance: distance, predictedDistance: distance + speed * 0.25)
        switch pan.state {
        case .began, .changed: changed(drag)
        case .ended, .cancelled, .failed: ended(drag)
        default: break
        }
    }
}
