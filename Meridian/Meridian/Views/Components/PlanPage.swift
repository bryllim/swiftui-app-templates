import SwiftUI

/// Where things stand across the page.
struct PlanColumns: Hashable {
    /// Times stand above titles. At the largest text sizes there is no room for both on a line.
    var isStacked: Bool
    /// How much larger than usual the times are.
    var scale = 1.0

    /// The ruler's edge. Its ticks reach back towards the times.
    var ruler: CGFloat { isStacked ? 34 : 24 + 73 * min(scale, 1.5) }
    /// The nights in one place, as a rail beside the ruler.
    var rail: CGFloat { ruler + 13 }
    var content: CGFloat { ruler + 27 }
    static let bar: CGFloat = 5
    /// How far to the side the bar of the second of two things that happen at once stands.
    static let lane: CGFloat = 7
}

/// The trip on its ruler: the light of each hour behind, the ticks, then everything planned.
struct PlanPage: View, Equatable {
    var content: PlanContent
    var onOpen: (TripItem.ID) -> Void = { _ in }
    var onAdd: (Day) -> Void = { _ in }
    var onMove: (TripItem, Int) -> Void = { _, _ in }
    static let nowID = "now"
    /// Not the entry's own name: that belongs to the row, whose place in the layout is the top of the page.
    static func id(_ day: Day) -> String { "jump-\(day.number)" }

    @State private var carry = PlanCarry()
    @State private var scroller = PageScroller()
    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 100

    nonisolated static func == (lhs: PlanPage, rhs: PlanPage) -> Bool { lhs.content == rhs.content }

    var body: some View {
        let layout = content.layout, columns = PlanColumns(isStacked: typeSize.isAccessibilitySize, scale: Double(textScale) / 100)
        ZStack(alignment: .topLeading) {
            NightGround(layout: layout)
            PlanTicks(layout: layout, columns: columns).fill(palette.outline.opacity(0.75).color).accessibilityHidden(true)
            StayRails(layout: layout, columns: columns).stroke(palette.outline.color, lineWidth: 1).accessibilityHidden(true)
            ForEach(layout.crossings) { crossing in
                CrossingMarks(crossing: crossing, layout: layout, columns: columns, wording: content.wording).opacity(carry.item?.id == crossing.id ? 0 : 1)
            }
            ForEach(layout.entries) { entry in row(entry, columns) }
            ForEach(content.days) { day in
                Placed(at: content.top(of: day.day) ?? 0) { Color.clear.frame(width: 1, height: 1).id(Self.id(day.day)) }
            }
            if content.isUnderWay, let y = layout.y(at: content.now) {
                Placed(at: max(y - 27, 0)) { NowLine(time: content.wording.time(content.now, in: content.here)).frame(height: 28, alignment: .bottom).id(Self.nowID) }
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, minHeight: layout.height + 60, alignment: .topLeading)
        .background { PageFinder(scroller: scroller).accessibilityHidden(true) }
        .onDisappear(perform: scroller.stop)
    }

    @ViewBuilder
    private func row(_ entry: PlanLayout.Entry, _ columns: PlanColumns) -> some View {
        let isCarried = carry.item.map { entry.id == "item-\($0.id)" } ?? false
        let view = PlanRow(entry: entry, columns: columns, wording: content.wording, isNext: isNext(entry), isPast: isPast(entry), shift: isCarried ? carry.minutes : nil,
                           gaps: gaps(entry), hasCrossing: content.layout.crossings.contains { "item-\($0.id)" == entry.id })
            .frame(height: entry.height, alignment: .topLeading)
            .background { if isCarried { LiftedGround() } }
            .contentShape(.rect)
        switch entry.kind {
        case .item(let item, _, _):
            view
                .onStillTap { onOpen(item.id) }
                .onLiftDrag { touch in
                    feel(carry.drag(item, by: touch.distance, in: content))
                    scroller.pull(at: touch.y, foot: NavArc.headroom) { feel(carry.scroll(by: $0, in: content)) }
                } ended: { touch in
                    scroller.stop()
                    let moved = withAnimation(environment.motion(Motion.settle)) { carry.putDown(at: touch.map { Double($0.distance) }, in: content) }
                    if let moved { onMove(moved.item, moved.minutes) }
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onOpen(item.id) }
                .accessibilityAction(named: "15 minutes earlier") { onMove(item, -15) }
                .accessibilityAction(named: "15 minutes later") { onMove(item, 15) }
                .offset(y: entry.top + (isCarried ? carry.distance : 0))
                .zIndex(isCarried ? 1 : 0)
        case .free(let day):
            Button { onAdd(day) } label: { view }.buttonStyle(PressStyle()).offset(y: entry.top)
        case .checkout(let item):
            view.onStillTap { onOpen(item.id) }.accessibilityAddTraits(.isButton).accessibilityAction { onOpen(item.id) }.offset(y: entry.top)
        case .day, .clockChange, .idle:
            view.allowsHitTesting(false).offset(y: entry.top)
        }
    }

    private func feel(_ step: PlanCarry.Step?) {
        switch step {
        case .lifted: haptics?.hold()
        case .ticked: haptics?.tick()
        case nil: break
        }
    }

    /// Where the scale breaks inside an entry, measured from its top.
    private func gaps(_ entry: PlanLayout.Entry) -> [Double] {
        guard case .item(let item, _, _) = entry.kind else { return [] }
        return content.layout.breaks.filter { $0.item == item.id }.map { $0.y - entry.top }
    }

    private func isNext(_ entry: PlanLayout.Entry) -> Bool {
        if case .item(let item, _, _) = entry.kind { return item.id == content.nextID }
        return false
    }

    private func isPast(_ entry: PlanLayout.Entry) -> Bool {
        guard content.isUnderWay else { return false }
        return switch entry.kind {
        case .item(let item, _, _): (item.kind == .stay ? item.start.date : item.end.date) <= content.now
        case .checkout(let item), .clockChange(let item): item.end.date <= content.now
        case .day, .idle, .free: false
        }
    }
}

/// What a row stands on while it is being carried.
private struct LiftedGround: View {
    @Environment(\.palette) private var palette

    var body: some View {
        RoundedRectangle(cornerRadius: 10).fill(palette.isDark ? Pigment(0x26282C).color : palette.raised.color)
            .shadow(color: .black.opacity(palette.isDark ? 0.7 : 0.2), radius: 18, y: 8)
            .padding(.horizontal, 10).padding(.top, -10).padding(.bottom, 2)
    }
}

/// Puts something at a height by laying out what is above it. An offset or padding would leave the scroll
/// view thinking it starts at the top.
private struct Placed<Content: View>: View {
    var at: Double
    @ViewBuilder var content: Content

    init(at: Double, @ViewBuilder content: () -> Content) { (self.at, self.content) = (at, content()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(width: 1, height: at)
            content
        }
    }
}

/// Day and night behind the page, from the sun's real height wherever the trip is at that hour.
private struct NightGround: View {
    var layout: PlanLayout

    @Environment(\.palette) private var palette

    var body: some View {
        if let picture {
            Image(decorative: picture, scale: 1).resizable().interpolation(.high)
                .frame(maxWidth: .infinity)
                .frame(height: CGFloat(picture.height) * PlanLayout.daylightStep)
                // The trip is over. The light goes with it, and not with a hard edge.
                .mask { VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 90) } }
        }
    }

    /// One pixel wide and one for each step down the page. Stretching it costs nothing.
    private var picture: CGImage? {
        let count = layout.daylight.count
        guard count > 0 else { return nil }
        var pixels = [UInt8]()
        pixels.reserveCapacity(count * 4)
        for level in layout.daylight {
            let colour = palette.night.mixed(with: palette.day, by: level)
            pixels += [colour.red, colour.green, colour.blue].map { UInt8(($0 * 255).rounded()) } + [255]
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let data = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: 1, height: count, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// One tick an hour, longer at six, noon, six and midnight. Where the hours are folded the ruler is broken
/// by two slanted cuts, as on a drawing of something too long for its paper.
private struct PlanTicks: Shape {
    var layout: PlanLayout
    var columns: PlanColumns

    func path(in rect: CGRect) -> Path {
        Path { path in
            for tick in layout.ticks where !layout.breaks.contains(where: { abs($0.y - tick.y) < 6 }) {
                let length: CGFloat = tick.hour % 12 == 0 ? 9 : (tick.hour % 6 == 0 ? 7 : 4.5)
                path.addRect(CGRect(x: columns.ruler - length, y: tick.y - 0.5, width: length, height: 1))
            }
            for cut in layout.breaks {
                for offset in [-2.5, 2.5] {
                    let y = cut.y + offset
                    path.move(to: CGPoint(x: columns.ruler - 11, y: y + 2.5))
                    path.addLine(to: CGPoint(x: columns.ruler - 1, y: y - 2.5))
                    path.addLine(to: CGPoint(x: columns.ruler - 1, y: y - 1.4))
                    path.addLine(to: CGPoint(x: columns.ruler - 11, y: y + 3.6))
                    path.closeSubpath()
                }
            }
        }
    }
}

/// A journey between time zones: hours by the clock left behind on one side of the bar, and by the clock
/// ahead on the other. They run side by side, so the difference can be seen all the way down.
private struct CrossingMarks: View {
    var crossing: PlanLayout.Crossing
    var layout: PlanLayout
    var columns: PlanColumns
    var wording: Wording

    @Environment(\.palette) private var palette
    @ScaledMetric(relativeTo: .caption2) private var clear: CGFloat = 26

    var body: some View {
        ZStack(alignment: .topLeading) {
            Path { path in
                for tick in crossing.ticks where !layout.breaks.contains(where: { abs($0.y - tick.y) < 6 }) {
                    let length: CGFloat = tick.hour % 12 == 0 ? 9 : (tick.hour % 6 == 0 ? 7 : 4.5)
                    path.addRect(CGRect(x: columns.ruler + PlanColumns.bar + 1, y: tick.y - 0.5, width: length, height: 1))
                }
            }
            .fill(palette.outline.opacity(0.75).color)
            // With times over titles there is no margin to write the hours in. The ticks still show them.
            if !columns.isStacked {
                ForEach(labels(layout.ticks), id: \.y) { tick in
                    label(tick).frame(width: columns.ruler - 14, alignment: .trailing).offset(y: tick.y - 9)
                }
                ForEach(labels(crossing.ticks), id: \.y) { tick in
                    label(tick).offset(x: columns.ruler + PlanColumns.bar + 14, y: tick.y - 9)
                }
            }
            ForEach(crossing.suns, id: \.y) { sun in
                HStack(spacing: 6) {
                    // Beside the title there is only room for the sign itself.
                    if sun.y - crossing.top > clear * 3.6, crossing.bottom - sun.y > clear { Text(sun.isRise ? "Sunrise" : "Sunset").textStyle(.small) }
                    IconView(.horizon, size: 19)
                }
                .foregroundStyle(palette.textQuiet.color)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, Metrics.margin)
                .offset(y: sun.y - 10)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func label(_ tick: PlanLayout.Tick) -> some View {
        Text(wording.hour(tick.hour)).textStyle(.small).foregroundStyle(palette.textQuiet.color).fixedSize()
    }

    /// Every sixth hour, where there is room between the words at either end.
    private func labels(_ ticks: [PlanLayout.Tick]) -> [PlanLayout.Tick] {
        ticks.filter { $0.hour % 6 == 0 && $0.y > crossing.top + clear * 3.3 && $0.y < crossing.bottom - clear }
    }
}

/// A bracket round the nights of each stay, open to the right. It lets the dates through.
private struct StayRails: Shape {
    var layout: PlanLayout
    var columns: PlanColumns

    func path(in rect: CGRect) -> Path {
        let x = columns.rail, foot: CGFloat = 5
        let dates = layout.entries.filter { if case .day = $0.kind { true } else { false } }
        return Path { path in
            for stay in layout.stays {
                let top = stay.top + 8
                path.move(to: CGPoint(x: x + foot, y: top))
                path.addLine(to: CGPoint(x: x, y: top))
                for date in dates where date.top > top && date.top < stay.bottom {
                    path.addLine(to: CGPoint(x: x, y: date.top + 8))
                    path.move(to: CGPoint(x: x, y: date.bottom - 14))
                }
                path.addLine(to: CGPoint(x: x, y: stay.bottom))
                path.addLine(to: CGPoint(x: x + foot, y: stay.bottom))
            }
        }
    }
}

private struct NowLine: View {
    var time: ClockText

    @Environment(\.palette) private var palette

    var body: some View {
        // The time stands on its line, clear of whatever comes just after it.
        VStack(alignment: .leading, spacing: 0) {
            ClockLabel(time: time, style: .captionStrong)
                .foregroundStyle(palette.ground.color)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(palette.text.color, in: .rect(topLeadingRadius: 3.5, topTrailingRadius: 3.5))
                .padding(.leading, Metrics.margin - 6)
            Rectangle().fill(palette.text.color).frame(height: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Now, \(time.spoken)")
    }
}
