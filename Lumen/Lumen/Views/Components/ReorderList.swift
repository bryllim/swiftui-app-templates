import SwiftUI

/// Rows dragged into order by their grips. A row is as tall as its name needs, so
/// nothing is cut short at large text sizes.
struct ReorderList: View {
    var rows: [ArrangeRow]
    var onMove: (ArrangeRow.ID, Int) -> Void
    var onDrop: () -> Void
    var onNudge: (ArrangeRow.ID, Int) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var scaledHeight = Self.rowHeight
    @State private var heights: [ArrangeRow.ID: CGFloat] = [:]
    @State private var dragged: ArrangeRow.ID?
    /// Where the dragged row's top edge was when it was picked up.
    @State private var startTop: CGFloat = 0
    @State private var translation: CGFloat = 0

    static let rowHeight: CGFloat = 60
    /// Rows get taller with the text, but past this it is only empty space.
    static let tallestRow: CGFloat = 84

    private var minimumHeight: CGFloat { min(scaledHeight, Self.tallestRow) }
    private var slots: RowSlots { RowSlots(heights: rows.map { heights[$0.id] ?? minimumHeight }) }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                let isDragged = row.id == dragged
                rowView(row, isDragged: isDragged)
                    // The row has already moved to its new slot; this keeps it under the finger.
                    .offset(y: isDragged ? startTop + translation - slots.top(of: index) : 0)
                    .zIndex(isDragged ? 1 : 0)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue("Place \(index + 1) of \(rows.count)")
                    .accessibilityAction(named: "Move up") { onNudge(row.id, -1) }
                    .accessibilityAction(named: "Move down") { onNudge(row.id, 1) }
            }
        }
    }

    private func rowView(_ row: ArrangeRow, isDragged: Bool) -> some View {
        HStack(spacing: 14) {
            // At the largest sizes the name needs this room to keep its words whole.
            if !typeSize.isAccessibilitySize {
                SettledDisc(diameter: 30, warmth: row.part.warmth, level: 1)
                    .scaleEffect(isDragged ? 1.2 : 1)
            }
            Text(row.name).textStyle(.heading)
                .foregroundStyle(palette.text.color)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, Metrics.small)
            Spacer(minLength: 0)
            IconView(.grip)
                .foregroundStyle(palette.outline.color)
                .frame(width: Metrics.target, height: minimumHeight)
                .contentShape(.rect)
                .highPriorityGesture(drag(row))
                .offset(x: 10)
        }
        .frame(minHeight: minimumHeight)
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { heights[row.id] = $0 }
        .background { palette.raised.color.opacity(isDragged ? 1 : 0) }
    }

    private func drag(_ row: ArrangeRow) -> some Gesture {
        // Global, because the row itself moves under the finger. It starts at once, which
        // is safe for scrolling because only the grip listens.
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                guard let index = rows.firstIndex(where: { $0.id == row.id }) else { return }
                if dragged == nil {
                    startTop = slots.top(of: index)
                    haptics?.tick()
                    withAnimation(environment.motion(Motion.tap)) { dragged = row.id }
                }
                translation = value.translation.height
                let target = slots.destination(of: index, draggedTo: startTop + translation)
                guard target != index else { return }
                haptics?.tick()
                withAnimation(environment.motion(Motion.settle)) { onMove(row.id, target) }
            }
            .onEnded { _ in
                withAnimation(environment.motion(Motion.settle)) {
                    dragged = nil
                    translation = 0
                }
                onDrop()
            }
    }
}

/// Where stacked rows of different heights sit, and where one lands when dragged.
struct RowSlots: Hashable, Sendable {
    var heights: [CGFloat]

    func top(of index: Int) -> CGFloat {
        heights.prefix(index).reduce(0, +)
    }

    /// The place whose top edge is nearest the dragged row's own. Places are measured
    /// between the other rows only, so the answer doesn't depend on where the row is
    /// now and can't flicker between two places.
    func destination(of index: Int, draggedTo top: CGFloat) -> Int {
        var others = heights
        others.remove(at: index)
        var place = 0
        var edge: CGFloat = 0
        for (offset, height) in others.enumerated() {
            guard top > edge + height / 2 else { break }
            edge += height
            place = offset + 1
        }
        return place
    }
}

#if DEBUG
#Preview("Rows") {
    PreviewStage(.loaded) { _ in
        ReorderList(rows: SampleJournal.make(today: Day(2026, 3, 12)).habits
            .map { ArrangeRow(id: $0.id, name: $0.name, part: $0.part) },
                    onMove: { _, _ in }, onDrop: {}, onNudge: { _, _ in })
            .padding(Metrics.margin)
    }
}
#endif
