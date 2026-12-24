import SwiftUI

/// Pulls a row aside to take it away. The word behind it comes into focus with the pull and turns solid
/// at the point where letting go will do it.
struct SwipeToRemove<Content: View>: View {
    let remove: () -> Void
    @ViewBuilder let content: Content
    @State private var pull = 0.0
    @Environment(\.motion) private var motion
    @Environment(\.isStandIn) private var isStandIn

    private static var enough: Double { 104 }

    var body: some View {
        content
            .background { if !isStandIn { Rectangle().fill(.ground) } }
            .offset(x: -pull)
            .background(alignment: .trailing) {
                Text("Remove")
                    .type(.label)
                    .foregroundStyle(.type)
                    .opacity(pull >= Self.enough ? 1 : min(pull / Self.enough, 1) * 0.5)
                    .blur(radius: max(0, 6 * (1 - pull / 60)))
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
            .onSidewaysDrag { drag in
                // To the right there is nothing, so it barely gives.
                let wanted = drag.distance < 0 ? Double(-drag.distance) : Double(-drag.distance) * 0.12
                if (wanted >= Self.enough) != (pull >= Self.enough) { Haptics.tick() }
                pull = wanted
            } ended: { drag in
                if pull >= Self.enough || -drag.predictedDistance > 260 {
                    Haptics.tap()
                    remove()
                } else {
                    withAnimation(motion(Motion.settle)) { pull = 0 }
                }
            }
    }
}

#Preview("Swipe") {
    SwipeToRemove {} content: {
        LedgerRow(label: "Morning mug", value: "€32.00", note: "Celadon").padding(.vertical, 20)
    }
    .padding(20)
    .background(.ground)
}
