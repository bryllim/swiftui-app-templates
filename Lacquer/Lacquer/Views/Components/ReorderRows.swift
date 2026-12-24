import SwiftUI

/// Rows that are dragged into order by their grips and swiped away to the left. A row is as tall as its words need,
/// so nothing is cut short at large text sizes.
struct ReorderRows<Item: Identifiable, Row: View>: View where Item.ID: Sendable {
    var items: [Item]
    /// Puts one just before another, or last. Called once, when the finger lets go.
    var move: (Item.ID, Item.ID?) -> Void
    var remove: (Item) -> Void
    @ViewBuilder var row: (Item) -> Row

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @State private var carry = RowCarry<Item.ID>()
    /// Falls back to false by itself if the system takes the touch away.
    @GestureState private var isDragging = false

    var body: some View {
        let shown = carry.arranged(items)
        VStack(spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
                let isHeld = item.id == carry.held, isSwiped = item.id == carry.swiped
                line(item)
                    // The row has already moved to its new place. This keeps it under the finger.
                    .offset(x: isSwiped ? carry.swipe : 0, y: carry.offset(of: item.id))
                    .opacity(isSwiped ? 1 - min(Double(-carry.swipe) / 220, 0.8) : 1)
                    .zIndex(isHeld ? 1 : 0)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue("Place \(index + 1) of \(shown.count)")
                    .accessibilityAction(named: "Move up") { if index > 0 { move(item.id, shown[index - 1].id) } }
                    .accessibilityAction(named: "Move down") { if index + 1 < shown.count { move(item.id, index + 2 < shown.count ? shown[index + 2].id : nil) } }
                    .accessibilityAction(named: "Remove") { remove(item) }
                    .transition(.opacity)
            }
        }
        .animation(environment.motion(Motion.settle), value: shown.map(\.id))
        .onChange(of: isDragging) { if !isDragging { withAnimation(environment.motion(Motion.settle)) { carry.cancel() } } }
    }

    private func line(_ item: Item) -> some View {
        HStack(spacing: 4) {
            row(item).frame(maxWidth: .infinity, alignment: .leading)
            IconView(.grip).foregroundStyle(palette.quiet).frame(width: 44).frame(minHeight: 44, maxHeight: .infinity)
                .contentShape(.rect).highPriorityGesture(drag(item)).offset(x: 10)
        }
        .frame(minHeight: 60)
        .background { if item.id == carry.held { palette.lifted.padding(.horizontal, -StageLayout.margin) } }
        .contentShape(.rect)
        .onRecordPan(changed: { carry.swipe(item.id, by: $0.moved.width) }, ended: { drag in
            if carry.isThrown(drag.moved.width, towards: drag.predicted.width) { remove(item) }
            withAnimation(environment.motion(Motion.settle)) { carry.settle() }
        })
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { carry.heights[item.id] = $0 }
    }

    private func drag(_ item: Item) -> some Gesture {
        // Global, because the row itself moves under the finger. It starts at once, which
        // is safe for scrolling because only the grip listens.
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isDragging) { _, isDragging, _ in isDragging = true }
            .onChanged { value in
                switch carry.drag(item.id, by: value.translation.height, among: items.map(\.id)) {
                case .lifted: haptics?.gap()
                case .passed: haptics?.pass()
                case nil: break
                }
            }
            .onEnded { value in
                withAnimation(environment.motion(Motion.settle)) {
                    if let landed = carry.drop(at: value.translation.height) { move(landed.id, landed.next) }
                }
            }
    }
}
