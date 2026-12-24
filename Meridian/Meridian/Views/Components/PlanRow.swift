import SwiftUI

/// One entry on the plan, drawn at its own height on the ruler.
struct PlanRow: View {
    var entry: PlanLayout.Entry
    var columns: PlanColumns
    var wording: Wording
    var isNext: Bool
    var isPast: Bool
    /// Minutes later than it was, while it is being moved.
    var shift: Int?
    /// Where the bar is cut because the hours are folded, from its top.
    var gaps: [Double] = []
    /// Whether the clock at the far end is shown beside this one's own.
    var hasCrossing = false

    @Environment(\.palette) private var palette

    var body: some View {
        Group {
            switch entry.kind {
            case .day(let day, let city): header(day, city)
            case .item(let item, let note, let lane): row(item, note, lane)
            case .checkout(let item): checkout(item)
            case .clockChange(let item): clocks(item)
            case .free: free
            case .idle: Color.clear.accessibilityHidden(true)
            }
        }
        .opacity(isPast ? 0.5 : 1)
    }

    // MARK: Day

    private func header(_ day: Day, _ city: String) -> some View {
        let layout = columns.isStacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
        return layout {
            Text(Wording.longDate(day)).textStyle(.heading).foregroundStyle(palette.text.color).frame(maxWidth: .infinity, alignment: .leading)
            Text(city).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, Metrics.margin)
        .frame(maxHeight: .infinity, alignment: .center)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Item

    private func row(_ item: TripItem, _ note: PlanNote?, _ lane: Int) -> some View {
        let shown = item.moved(byMinutes: shift ?? 0)
        return ZStack(alignment: .topLeading) {
            if item.kind != .stay {
                CutBar(gaps: gaps)
                    .fill((isNext ? palette.sign : (item.kind.isTravel ? palette.text : palette.outline)).color)
                    .frame(width: PlanColumns.bar, height: max(entry.height - 6, 8))
                    .offset(x: columns.ruler + CGFloat(lane) * PlanColumns.lane)
            }
            timed(wording.time(shown.start), isSign: isNext) { words(item, note, day: shift == nil ? nil : shown.start.day) }
            if item.kind.isTravel, entry.height > (columns.isStacked ? 420 : 90) {
                arrival(shown).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(item, note))
    }

    /// The length of something, cut through where the scale is.
    private struct CutBar: Shape {
        var gaps: [Double]

        func path(in rect: CGRect) -> Path {
            Path { path in
                var top = rect.minY, slant: CGFloat = 0
                for (gap, isLast) in gaps.map({ ($0, false) }) + [(Double(rect.maxY), true)] {
                    let end = isLast ? rect.maxY : gap - 2.5, lean: CGFloat = isLast ? 0 : 1.3
                    path.move(to: CGPoint(x: rect.minX, y: top + slant))
                    path.addLine(to: CGPoint(x: rect.maxX, y: top - slant))
                    path.addLine(to: CGPoint(x: rect.maxX, y: end - lean))
                    path.addLine(to: CGPoint(x: rect.minX, y: end + lean))
                    path.closeSubpath()
                    (top, slant) = (gap + 2.5, 1.3)
                }
            }
        }
    }

    /// A time in the margin with its words beside it, or over them when they are too large for that.
    @ViewBuilder
    private func timed(_ clock: ClockText, isSign: Bool = false, isQuiet: Bool = false, @ViewBuilder words: () -> some View) -> some View {
        if columns.isStacked {
            VStack(alignment: .leading, spacing: 2) {
                time(clock, isSign: isSign, isQuiet: isQuiet)
                words()
            }
            .padding(.leading, columns.content).padding(.trailing, Metrics.margin)
        } else {
            ZStack(alignment: .topLeading) {
                time(clock, isSign: isSign, isQuiet: isQuiet).padding(.leading, Metrics.margin)
                words().padding(.leading, columns.content).padding(.trailing, Metrics.margin)
            }
        }
    }

    private func time(_ time: ClockText, isSign: Bool, isQuiet: Bool) -> some View {
        Group {
            if isSign {
                SignPlate(time: time, style: .bodyStrong).offset(x: columns.isStacked ? 0 : -6, y: -2)
            } else {
                ClockLabel(time: time, style: isQuiet ? .caption : .bodyStrong).foregroundStyle((isQuiet ? palette.textQuiet : palette.text).color)
            }
        }
    }

    /// - Parameter day: The day it would land on, said while it is being carried.
    private func words(_ item: TripItem, _ note: PlanNote?, day: Day?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .top, spacing: 8) {
                Text(item.title).textStyle(.bodyStrong).foregroundStyle(palette.text.color).lineLimit(2).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                if !columns.isStacked { IconView(Icon(item.kind), size: 19).foregroundStyle(palette.outline.color) }
            }
            Text(day.map(Wording.longDate) ?? detail(item)).textStyle(.caption).foregroundStyle(palette.textQuiet.color).lineLimit(columns.isStacked ? 2 : 1)
            if hasCrossing, !columns.isStacked {
                Text("\(wording.time(item.start.date, in: item.end.zone).spoken) in \(Atlas.place(item.to)?.city ?? "")").textStyle(.caption).foregroundStyle(palette.textQuiet.color).lineLimit(1)
            } else if !item.note.isEmpty, entry.height > (columns.isStacked ? 420 : 80) {
                Text(item.note).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
            }
            if let note {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    IconView(.caution, size: 15).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
                    Text(wording.note(note.problem)).textStyle(.captionStrong).lineLimit(2)
                }
                .foregroundStyle(palette.text.color)
                .padding(.top, 3)
            }
        }
    }

    /// The end of a journey. Across time zones the clock being left goes in the margin, still beside its own hours.
    private func arrival(_ item: TripItem) -> some View {
        timed(hasCrossing && !columns.isStacked ? wording.time(item.end.date, in: item.start.zone) : wording.time(item.end), isQuiet: true) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if hasCrossing, !columns.isStacked { ClockLabel(time: wording.time(item.end), style: .bodyStrong).foregroundStyle(palette.text.color) }
                Text("Arrive \(Atlas.place(item.to)?.name ?? "")").textStyle(.caption).foregroundStyle(palette.textQuiet.color).lineLimit(1)
            }
        }
    }

    private func detail(_ item: TripItem) -> String {
        item.needsBooking && !item.isBooked ? "\(Wording.detail(item)), not booked" : Wording.detail(item)
    }

    // MARK: The rest

    private func checkout(_ item: TripItem) -> some View {
        timed(wording.time(item.end), isQuiet: true) {
            Text("Check out of \(item.title)").textStyle(.caption).foregroundStyle(palette.textQuiet.color).lineLimit(columns.isStacked ? 2 : 1)
        }
        .accessibilityElement(children: .combine)
    }

    private func clocks(_ item: TripItem) -> some View {
        Text(wording.clockChange(item))
            .textStyle(.captionStrong).foregroundStyle(palette.text.color)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, columns.content).padding(.trailing, Metrics.margin)
    }

    private var free: some View {
        HStack(spacing: 14) {
            GyroMark(.idle, diameter: 46)
            VStack(alignment: .leading, spacing: 0) {
                Text("Nothing planned").textStyle(.body).foregroundStyle(palette.text.color)
                Text("Add something").textStyle(.caption).foregroundStyle(palette.textQuiet.color)
            }
            Spacer(minLength: 0)
            IconView(.plus, size: 20).foregroundStyle(palette.outline.color)
        }
        .padding(.leading, columns.isStacked ? columns.content : columns.content - 4).padding(.trailing, Metrics.margin)
        .accessibilityElement(children: .combine)
    }

    private func spoken(_ item: TripItem, _ note: PlanNote?) -> String {
        var parts = [isNext ? "Next" : nil, wording.time(item.start).spoken, item.title, detail(item)].compactMap { $0 }
        if item.kind.isTravel { parts.append("arrives \(wording.time(item.end).spoken)") }
        if let note { parts.append(wording.note(note.problem)) }
        return parts.joined(separator: ", ")
    }
}

extension Icon {
    init(_ kind: TripItem.Kind) {
        self = switch kind {
        case .flight: .flight
        case .train: .train
        case .stay: .stay
        case .place: .place
        case .reservation: .reservation
        }
    }
}
