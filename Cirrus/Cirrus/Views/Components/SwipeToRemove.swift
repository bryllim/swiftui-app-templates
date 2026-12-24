import SwiftUI

/// Slides aside to show Remove. A short swipe leaves it open, and a long one removes at once.
struct SwipeToRemove<Content: View>: View {
    var isOpen: Bool
    var isEnabled: Bool
    var swipes: SwipeGuard
    var setOpen: (Bool) -> Void
    /// Says whether it worked. If not, the row comes back.
    var remove: () async -> Bool
    @ViewBuilder var content: Content

    /// Where the row was when the finger went down, while it is down.
    @State private var origin: CGFloat?
    @State private var travel: CGFloat = 0
    @State private var width: CGFloat = 393
    @State private var isPastEnd = false
    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics

    private static var handle: CGFloat { 112 }

    var body: some View {
        content
            .offset(x: travel)
            .background(alignment: .trailing) {
                Button(action: commit) {
                    Text("Remove").typeStyle(.button).foregroundStyle(Ink.light).frame(width: Self.handle).frame(maxHeight: .infinity).contentShape(.rect)
                }
                .buttonStyle(PressStyle())
                .opacity(min(-travel / Self.handle, 1))
                // It keeps up with the row once there is no question what letting go will do.
                .offset(x: isPastEnd ? min(travel + Self.handle, 0) : 0)
                .animation(environment.motion(Motion.settle), value: isPastEnd)
                .allowsHitTesting(isOpen)
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
            .onSidewaysDrag({ if isEnabled { follow($0) } }, ended: { if isEnabled { release($0) } })
            .onChange(of: isOpen) { _, open in if origin == nil { rest(open) } }
            .onChange(of: isEnabled) { if !isEnabled { rest(false) } }
    }

    private func follow(_ drag: SidewaysDrag) {
        swipes.moved()
        let from = origin ?? travel, reached = from + drag.distance
        origin = from
        // It only goes left. To the right it gives a little and comes back.
        travel = reached > 0 ? reached * 0.12 : reached
        let past = travel < -width * 0.52
        if past != isPastEnd {
            haptics?.settle()
            isPastEnd = past
        }
    }

    private func release(_ drag: SidewaysDrag) {
        swipes.ended()
        // Judged by where the finger lifted, not by the last step before that.
        let from = origin ?? travel, projected = from + drag.predictedDistance
        origin = nil
        if from + drag.distance < -width * 0.52 || projected < -width * 0.9 { commit() } else { rest(projected < -Self.handle * 0.55) }
    }

    private func rest(_ open: Bool) {
        withAnimation(environment.motion(Motion.settle)) { travel = open ? -Self.handle : 0 }
        isPastEnd = false
        setOpen(open)
    }

    private func commit() {
        withAnimation(environment.motion(Motion.settle)) { travel = -width } completion: {
            Task { if await !remove() { rest(false) } }
        }
    }
}
