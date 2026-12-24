import SwiftUI
import UIKit

/// Where a finger that has picked something up has got to.
struct LiftedTouch: Equatable {
    /// How far down it has moved since it began to hold.
    var distance: CGFloat
    /// Its height in the window.
    var y: CGFloat
}

extension View {
    /// Hold to lift something, then drag it up or down. Until it lifts, the touch belongs to the page and scrolls it.
    /// - Parameters:
    ///   - changed: Called with no distance at the moment it lifts.
    ///   - ended: Where it was put down, or nothing if the touch was taken away.
    func onLiftDrag(changed: @escaping (LiftedTouch) -> Void, ended: @escaping (LiftedTouch?) -> Void) -> some View {
        modifier(LiftDragModifier(changed: changed, ended: ended))
    }
}

/// Follows one long press. SwiftUI makes it once and keeps it for as long as the view lives, so what it calls is
/// handed to it again on every update: kept from the first, it would answer with what was true before the drag.
@MainActor
final class LiftTracker {
    var changed: (LiftedTouch) -> Void
    var ended: (LiftedTouch?) -> Void
    private var start: CGFloat?

    init(changed: @escaping (LiftedTouch) -> Void, ended: @escaping (LiftedTouch?) -> Void) { (self.changed, self.ended) = (changed, ended) }

    func handle(_ state: UIGestureRecognizer.State, at y: CGFloat) {
        let touch = LiftedTouch(distance: y - (start ?? y), y: y)
        switch state {
        case .began:
            start = y
            changed(LiftedTouch(distance: 0, y: y))
        case .changed: changed(touch)
        case .ended:
            start = nil
            ended(touch)
        case .cancelled, .failed:
            start = nil
            ended(nil)
        default: break
        }
    }
}

private struct LiftDragModifier: ViewModifier {
    let changed: (LiftedTouch) -> Void
    let ended: (LiftedTouch?) -> Void
    /// Falls back by itself when the system takes the touch away, which never ends the gesture.
    @GestureState private var isHeld = false

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.gesture(LiftPress(changed: changed, ended: ended))
        } else {
            content.gesture(fallback).onChange(of: isHeld) { _, held in if !held { ended(nil) } }
        }
    }

    private var fallback: some Gesture {
        LongPressGesture(minimumDuration: 0.35)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .updating($isHeld) { value, isHeld, _ in if case .second(true, _) = value { isHeld = true } }
            .onChanged { if case .second(true, let drag?) = $0 { changed(Self.touch(drag)) } }
            .onEnded { if case .second(true, let drag?) = $0 { ended(Self.touch(drag)) } }
    }

    private static func touch(_ drag: DragGesture.Value) -> LiftedTouch { LiftedTouch(distance: drag.translation.height, y: drag.location.y) }
}

/// UIKit's long press goes on reporting where the finger is, and a scroll view gives way to it once it has begun.
@available(iOS 18, *)
private struct LiftPress: UIGestureRecognizerRepresentable {
    let changed: (LiftedTouch) -> Void
    let ended: (LiftedTouch?) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> LiftTracker { LiftTracker(changed: changed, ended: ended) }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let press = UILongPressGestureRecognizer()
        press.minimumPressDuration = 0.35
        return press
    }

    func updateUIGestureRecognizer(_ press: UILongPressGestureRecognizer, context: Context) {
        (context.coordinator.changed, context.coordinator.ended) = (changed, ended)
    }

    func handleUIGestureRecognizerAction(_ press: UILongPressGestureRecognizer, context: Context) {
        context.coordinator.handle(press.state, at: context.converter.location(in: .global).y)
    }
}
