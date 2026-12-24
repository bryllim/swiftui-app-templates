import SwiftUI

/// Something on its way into the bag.
struct Flight: Identifiable, Equatable {
    let id = UUID()
    let photograph: Photograph
    /// The object, in global coordinates, and the count it lands on.
    let from: CGRect
    let to: CGRect
}

/// Shrinks the object along one clean arc until it is no bigger than the number it becomes.
struct FlightView: View {
    let flight: Flight
    let landed: () -> Void
    @State private var progress = 0.0

    var body: some View {
        FlyingObject(flight: flight, progress: progress)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                // Off quickly: the first frames are the answer to the tap.
                withAnimation(.timingCurve(0.3, 0.1, 0.25, 1, duration: 0.62)) { progress = 1 } completion: { landed() }
            }
    }
}

private struct FlyingObject: View, Animatable {
    let flight: Flight
    var progress: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let start = CGPoint(x: flight.from.midX, y: flight.from.midY), end = CGPoint(x: flight.to.midX, y: flight.to.midY)
        let t = progress
        // Leaves sideways and arrives from below, so the path never doubles back.
        let bend = CGPoint(x: end.x, y: start.y - (start.y - end.y) * 0.18)
        let x = (1 - t) * (1 - t) * start.x + 2 * (1 - t) * t * bend.x + t * t * end.x
        let y = (1 - t) * (1 - t) * start.y + 2 * (1 - t) * t * bend.y + t * t * end.y
        let small = 9 / max(flight.from.width, flight.from.height, 1), shrink = 1 - (1 - small) * t
        let size = CGSize(width: flight.from.width * shrink, height: flight.from.height * shrink)
        ObjectAt(photograph: flight.photograph, rect: CGRect(x: x - size.width / 2, y: y - size.height / 2, width: size.width, height: size.height))
            .opacity(t > 0.9 ? (1 - t) / 0.1 : 1)
    }
}

/// A photograph moved and scaled so that the object in it, not its frame, fills a rectangle on screen.
struct ObjectAt: View {
    let photograph: Photograph
    /// In global coordinates.
    let rect: CGRect

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin, object = photograph.object
            let scale = max(rect.width / max(object.width, 1), 0.001)
            PhotographView(photograph: photograph)
                .scaleEffect(scale)
                .position(x: rect.midX - origin.x - (object.midX - photograph.size.width / 2) * scale,
                          y: rect.midY - origin.y - (object.midY - photograph.size.height / 2) * scale)
        }
    }
}
