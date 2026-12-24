import SwiftUI

/// The buttons along the top of a page. They stay put, and the page fades out before it reaches them.
struct PageBar<Trailing: View>: View {
    var back: (() -> Void)?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 0) {
            if let back { IconButton(icon: .back, label: "Back", action: back) }
            Spacer()
            trailing
        }
        .padding(.horizontal, Metrics.margin - 10)
        .frame(minHeight: Metrics.target)
    }
}

extension View {
    /// Lets a page dissolve as it passes under the buttons along the top.
    func fadesUnderBar() -> some View {
        mask {
            VStack(spacing: 0) {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.45), .init(color: .black, location: 1)],
                               startPoint: .top, endPoint: .bottom).frame(height: Metrics.target + 12)
                Color.black.ignoresSafeArea(edges: .bottom)
            }
        }
    }

    /// A swipe in from the left edge goes back, as it does everywhere else on the phone.
    func onSwipeBack(_ action: @escaping () -> Void) -> some View {
        // The page holds the escape gesture itself. Without this it is given to the first thing on the page, the back
        // button, along with the shape of the whole page. The same happens to the drag unless it comes after.
        accessibilityElement(children: .contain)
            .accessibilityAction(.escape, action)
            // On the page and not on a clear strip laid over its edge: the pan never got the touch from there.
            .contentShape(.interaction, .rect)
            .onSidewaysDrag(edge: 24) { _ in } ended: { if $0.predictedDistance > 120 { action() } }
    }
}
