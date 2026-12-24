import SwiftUI

/// Every trip on one long line, from the first one taken down to the last one planned, with today between them.
struct TripsSheet: View {
    @State private var model: TripsViewModel
    let root: RootViewModel
    var onClose: () -> Void

    @Environment(\.palette) private var palette

    init(model: TripsViewModel, root: RootViewModel, onClose: @escaping () -> Void) {
        _model = State(initialValue: model)
        (self.root, self.onClose) = (root, onClose)
    }

    var body: some View {
        BottomSheet(title: "Trips", onDismissed: onClose) {
            SheetStage(model: model, emptyTitle: "No trips yet", emptyMessage: "Each one you plan takes its place on a line here, and stays when it is over.", height: 440) { bones } page: { content in
                TripLine(content: content, root: root) { id in Task { await model.delete(id) } }
            }
        } footer: {
            if model.state.value != nil || isEmpty { NewTripButton(root: root) }
        }
        .task { await model.observe() }
    }

    private var isEmpty: Bool { if case .empty = model.state { true } else { false } }

    private var bones: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(["Lisbon", "Japan", "Patagonia"], id: \.self) { name in
                HStack(spacing: 16) {
                    SkeletonBar("mark", .display).frame(width: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        SkeletonBar(name, .title)
                        SkeletonBar("20 to 24 September", .caption)
                    }
                }
                .frame(height: 96)
                .padding(.leading, 24)
            }
        }
    }
}

private struct NewTripButton: View {
    let root: RootViewModel

    var body: some View {
        Button("Plan a trip") { root.show(.tripForm(nil)) }.buttonStyle(PrimaryButtonStyle()).padding(.vertical, Metrics.small)
    }
}

private struct TripLine: View {
    var content: TripsContent
    let root: RootViewModel
    var onDelete: (Trip.ID) -> Void

    @State private var open: Trip.ID?
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(content.past) { stop in
                gap(stop.gap)
                TripStopRow(stop: stop, open: $open, root: root) { onDelete(stop.id) }
            }
            if !content.past.isEmpty { gap(20) }
            today
            ForEach(content.ahead) { stop in
                gap(stop.gap)
                TripStopRow(stop: stop, open: $open, root: root) { onDelete(stop.id) }
            }
            ForEach(content.undated) { stop in TripStopRow(stop: stop, open: $open, root: root) { onDelete(stop.id) } }
        }
    }

    private var today: some View {
        HStack(spacing: 10) {
            Rectangle().fill(palette.text.color).frame(width: 13, height: 2)
            Text("Today, \(content.today)").textStyle(.captionStrong).foregroundStyle(palette.text.color).layoutPriority(1)
            Rectangle().fill(palette.hairline.color).frame(height: 1)
        }
        .frame(minHeight: 26)
        .accessibilityElement(children: .combine)
    }

    /// Time between trips: a tick a week. A long wait is cut short, with the same break in the scale as on the plan.
    @ViewBuilder
    private func gap(_ days: Int) -> some View {
        if days > 0 {
            GapTicks(weeks: min(Double(days) / 7, 7), isCut: days > 49).fill(palette.outline.color)
                .frame(height: min(Double(days) / 7, 7) * 8 + 4)
                .accessibilityHidden(true)
        }
    }

    private struct GapTicks: Shape {
        var weeks: Double
        var isCut: Bool

        func path(in rect: CGRect) -> Path {
            Path { path in
                for week in 0...Int(weeks) {
                    if isCut, week == 3 || week == 4 { continue }
                    path.addRect(CGRect(x: 0, y: CGFloat(week) * 8 + 2, width: 5, height: 1))
                }
                guard isCut else { return }
                for offset in [0.0, 5.0] {
                    let y = 28 + offset
                    path.addLines([CGPoint(x: 0, y: y + 2.5), CGPoint(x: 11, y: y - 2.5), CGPoint(x: 11, y: y - 1.4), CGPoint(x: 0, y: y + 3.6)])
                    path.closeSubpath()
                }
            }
        }
    }
}

/// One trip. Tap to open it, swipe left to edit or delete it.
private struct TripStopRow: View {
    var stop: TripStop
    @Binding var open: Trip.ID?
    let root: RootViewModel
    var onDelete: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.dismissSheet) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        SwipeRow(id: stop.id, open: $open, actions: [RowAction(title: "Edit", perform: edit), RowAction(title: "Delete", perform: onDelete)]) {
            row.contentShape(.rect).onStillTap(perform: go)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stop.name), \(stop.dates), \(stop.standing)")
        .accessibilityAddTraits(stop.isOpen ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, go)
        .accessibilityAction(named: "Edit", edit)
        .accessibilityAction(named: "Delete", onDelete)
    }

    private var row: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 16))
        return HStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 1.5).fill((stop.isNext ? palette.sign : palette.outline).color).frame(width: 5)
            layout {
                GyroMark(state: stop.gyro, diameter: 64)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 8) {
                        Text(stop.name).textStyle(.title).foregroundStyle(palette.text.color)
                        if stop.isOpen { IconView(.check, size: 17).foregroundStyle(palette.textQuiet.color).padding(.top, 5) }
                    }
                    Text(stop.dates == stop.standing ? stop.dates : "\(stop.standing). \(stop.dates)").textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 88)
    }

    private func go() {
        root.open(stop.id)
        dismiss()
    }

    private func edit() { root.show(.tripForm(stop.id)) }
}

#if DEBUG
#Preview("Trips, dark") { PreviewStage(.now, sheets: [.trips]) }
#Preview("Trips, light") { PreviewStage(.now, sheets: [.trips], scheme: .light) }
#Preview("Trips, loading, dark") { PreviewStage(.now, .loading, sheets: [.trips]) }
#Preview("Trips, loading, light") { PreviewStage(.now, .loading, sheets: [.trips], scheme: .light) }
#Preview("Trips, empty, dark") { PreviewStage(.now, .empty, sheets: [.trips]) }
#Preview("Trips, empty, light") { PreviewStage(.now, .empty, sheets: [.trips], scheme: .light) }
#Preview("Trips, error, dark") { PreviewStage(.now, .error, sheets: [.trips]) }
#Preview("Trips, error, light") { PreviewStage(.now, .error, sheets: [.trips], scheme: .light) }
#endif
