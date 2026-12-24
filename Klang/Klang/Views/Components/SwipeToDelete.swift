import SwiftUI

/// A row that slides aside to show Delete. A short swipe leaves it open, a long one deletes at once.
struct SwipeToDelete<Content: View>: View {
    let isOpen: Bool
    let setOpen: (Bool) -> Void
    /// Says whether it worked. If not, the row comes back.
    let delete: () async -> Bool
    @ViewBuilder let content: Content
    /// Where the row was when the finger went down, while it is down.
    @State private var origin: CGFloat?
    @State private var travel: CGFloat = 0
    @State private var width: CGFloat = 400
    @State private var isPastEnd = false
    @Environment(\.motion) private var motion

    private let handle: CGFloat = 104

    var body: some View {
        content
            .offset(x: travel)
            .background(alignment: .trailing) {
                TextButton(title: "Delete", icon: .trash, action: commit)
                    .fixedSize().padding(.trailing, 24)
                    .opacity(min(-travel / handle, 1))
                    // It keeps up with the row once there is no question what letting go will do.
                    .offset(x: isPastEnd ? min(travel + handle, 0) : 0)
                    .animation(motion.settle, value: isPastEnd)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            .background { GeometryReader { proxy in Color.clear.onAppear { width = proxy.size.width } } }
            .onSidewaysDrag({ drag in
                let from = origin ?? travel
                origin = from
                let reached = from + drag.distance
                // It only goes left. To the right it gives a little and comes back.
                travel = reached > 0 ? reached * 0.12 : reached
                isPastEnd = travel < -width * 0.52
            }, ended: { drag in
                let projected = (origin ?? 0) + drag.predictedDistance
                origin = nil
                if isPastEnd || projected < -width * 0.9 { commit() } else { rest(projected < -handle * 0.55) }
            })
            .onChange(of: isOpen) { _, open in if origin == nil { rest(open) } }
            .sensoryFeedback(.impact(weight: .medium), trigger: isPastEnd) { _, past in past }
            .accessibilityAction(named: "Delete") { Task { _ = await delete() } }
    }

    private func rest(_ open: Bool) {
        withAnimation(motion.settle) { travel = open ? -handle - 8 : 0 }
        isPastEnd = false
        if open != isOpen { setOpen(open) }
    }

    private func commit() {
        withAnimation(motion.settle) { travel = -width } completion: {
            Task { if await !delete() { rest(false) } }
        }
    }
}

#Preview("Swipe to delete") {
    @Previewable @State var open = false
    SwipeToDelete(isOpen: open, setOpen: { open = $0 }, delete: { false }) {
        Text("Heavy squats").type(.row).padding(24).frame(maxWidth: .infinity, alignment: .leading)
    }
}
