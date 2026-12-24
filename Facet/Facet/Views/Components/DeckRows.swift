import SwiftUI

/// A deck in the list: its stone, its name, how much is known and how much is due.
struct DeckLine: View {
    var row: DeckRow
    var isArranging = false

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 20) {
            if !typeSize.isAccessibilitySize {
                StoneView(look: StoneLook(choice: row.stone, share: row.share, mood: row.share == 0 ? .rough : .studying), diameter: 62,
                          isTouchable: false, entrance: .zero)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name).textStyle(.heading).foregroundStyle(palette.text.color)
                Text(row.detail).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                if typeSize.isAccessibilitySize { due }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize, !isArranging { due }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 17)
        .contentShape(.rect)
    }

    @ViewBuilder
    private var due: some View {
        if row.due > 0 { Text("\(row.due) due").textStyle(.caption).foregroundStyle(palette.text.color).fixedSize() }
    }
}

/// The decks with a grip on each, to be dragged into another order.
struct ArrangeList: View {
    var rows: [DeckRow]
    var onMove: (Deck.ID, Int) -> Void
    /// Called with the place it was let go at.
    var onDrop: (Deck.ID, Int) -> Void
    var onNudge: (Deck.ID, Int) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @State private var heights: [Deck.ID: CGFloat] = [:]
    @State private var held: HeldRow?

    private var slots: RowSlots { RowSlots(heights: rows.map { heights[$0.id] ?? 96 }) }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                let isDragged = row.id == held?.id
                HStack(spacing: Metrics.small) {
                    DeckLine(row: row, isArranging: true)
                    IconView(.grip).foregroundStyle(palette.outline.color)
                        .frame(width: Metrics.target, height: 64)
                        .contentShape(.rect)
                        .highPriorityGesture(drag(row))
                        .offset(x: 10)
                }
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { heights[row.id] = $0 }
                .background { palette.ground.color.opacity(isDragged ? 1 : 0) }
                // It already has its new place in the list, and this keeps it under the finger.
                .offset(y: isDragged ? (held?.top ?? 0) - slots.top(of: index) : 0)
                .zIndex(isDragged ? 1 : 0)
                .accessibilityElement(children: .combine)
                .accessibilityValue("Place \(index + 1) of \(rows.count)")
                .accessibilityAction(named: "Move up") { onNudge(row.id, -1) }
                .accessibilityAction(named: "Move down") { onNudge(row.id, 1) }
            }
        }
    }

    private func drag(_ row: DeckRow) -> some Gesture {
        // Global, because the row itself moves under the finger. It starts at once, which is safe for scrolling
        // because only the grip listens.
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                if held == nil, let index = rows.firstIndex(where: { $0.id == row.id }) {
                    held = HeldRow(id: row.id, index: index, slots: slots)
                    haptics?.tick()
                }
                guard let place = held?.move(by: value.translation.height) else { return }
                haptics?.tick()
                withAnimation(environment.motion(Motion.settle)) { onMove(row.id, place) }
            }
            .onEnded { value in
                guard var last = held else { return }
                _ = last.move(by: value.translation.height)
                withAnimation(environment.motion(Motion.settle)) { held = nil }
                onDrop(last.id, last.place)
            }
    }
}

/// A row under a finger. Everything is measured from where the rows stood when it was picked up, because the closures
/// of a gesture may go on seeing the list as it was then.
struct HeldRow: Hashable, Sendable {
    let id: Deck.ID
    private let index: Int
    private let slots: RowSlots
    private(set) var place: Int
    /// Where its top edge is now.
    private(set) var top: CGFloat

    init(id: Deck.ID, index: Int, slots: RowSlots) {
        (self.id, self.index, self.slots, place, top) = (id, index, slots, index, slots.top(of: index))
    }

    /// Follows the finger, and says which place it has come to if that is a new one.
    mutating func move(by distance: CGFloat) -> Int? {
        top = slots.top(of: index) + distance
        let next = slots.destination(of: index, draggedTo: top)
        guard next != place else { return nil }
        place = next
        return next
    }
}

/// Where stacked rows of different heights sit, and where one lands when it is dragged.
struct RowSlots: Hashable, Sendable {
    var heights: [CGFloat]

    func top(of index: Int) -> CGFloat { heights.prefix(index).reduce(0, +) }

    /// The place whose top edge is nearest the dragged row's own. Places are measured between the other rows only, so
    /// the answer does not depend on where the row is now and cannot flicker between two.
    func destination(of index: Int, draggedTo top: CGFloat) -> Int {
        var others = heights, place = 0, edge: CGFloat = 0
        others.remove(at: index)
        for (offset, height) in others.enumerated() {
            guard top > edge + height / 2 else { break }
            edge += height
            place = offset + 1
        }
        return place
    }
}
