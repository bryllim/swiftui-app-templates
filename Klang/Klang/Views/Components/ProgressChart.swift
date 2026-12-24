import SwiftUI

/// A lift over time on fine graph paper: a line for the estimated max, thin bars for volume. Drag to read any session.
struct ProgressChart: View {
    let points: [ProgressPoint]
    let metric: ProgressMetric
    let focusedIndex: Int?
    let unit: WeightUnit
    let calendar: Calendar
    /// The short value written beside the marker.
    let label: (ProgressPoint) -> String
    let describe: (ProgressPoint) -> String
    let scrub: (Int?) -> Void

    @State private var growth = 0.0
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    var body: some View {
        let scale = PlotScale(points: points, unit: unit, fromZero: metric == .volume)
        let dates = PlotCalendar(dates: points.map(\.date), calendar: calendar)
        GeometryReader { proxy in
            let spots = positions(scale, dates, size: proxy.size)
            ZStack(alignment: .topLeading) {
                GraphPaper(rows: scale.fineTicks.map(scale.share), labelled: scale.ticks.map(scale.share), columns: dates.weeks,
                           months: dates.months.map(\.share))
                PlotMarks(growth: growth, positions: spots, records: Set(points.indices.filter { points[$0].isRecord }),
                          focused: shown, isScrubbing: focusedIndex != nil, isBars: metric == .volume)
                axis(scale, dates, size: proxy.size)
                marker(spots, size: proxy.size)
            }
            .contentShape(Rectangle())
            .onSidewaysDrag { scrub(nearest(spots, to: $0.location.x)) } ended: { _ in scrub(nil) }
            .simultaneousGesture(SpatialTapGesture().onEnded { scrub(nearest(spots, to: $0.location.x)) })
        }
        .sensoryFeedback(.selection, trigger: focusedIndex)
        .onAppear { withAnimation(motion.warm) { growth = 1 } }
        .onChange(of: points) { replay() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chart, \(points.count) sessions")
        .accessibilityValue(points.indices.contains(shown) ? describe(points[shown]) : "")
        .accessibilityHint("Swipe up or down to move between sessions")
        .accessibilityAdjustableAction { direction in scrub(shown + (direction == .increment ? 1 : -1)) }
        .accessibilityChartDescriptor(ProgressChartDescriptor(points: points, unit: unit))
    }

    private var shown: Int { focusedIndex ?? points.count - 1 }

    private func replay() {
        growth = 0
        withAnimation(motion.warm) { growth = 1 }
    }

    // MARK: Layout

    private func positions(_ scale: PlotScale, _ dates: PlotCalendar, size: CGSize) -> [CGPoint] {
        points.map { point in
            CGPoint(x: GraphPaper.x(dates.share(of: point.date), width: size.width),
                    y: GraphPaper.y(scale.share(of: Weight(point.kilograms, .kilograms).value(in: unit)), height: size.height))
        }
    }

    private func nearest(_ spots: [CGPoint], to x: CGFloat) -> Int? {
        spots.indices.min { abs(spots[$0].x - x) < abs(spots[$1].x - x) }
    }

    /// Values down the left, months along the bottom. The paper leaves both a margin, so no data is drawn behind them.
    private func axis(_ scale: PlotScale, _ dates: PlotCalendar, size: CGSize) -> some View {
        // Past a year and a bit, every month is more names than there is room for.
        let every = max(1, Int((Double(dates.months.count) / 6).rounded(.up)))
        return ZStack(alignment: .topLeading) {
            ForEach(scale.ticks, id: \.self) { tick in
                Text(tick.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)))).fixedSize()
                    .position(x: GraphPaper.left / 2 + 6, y: GraphPaper.y(scale.share(of: tick), height: size.height))
            }
            ForEach(Array(dates.months.enumerated()), id: \.offset) { index, month in
                let x = GraphPaper.x(month.share, width: size.width)
                if index % every == 0, x < size.width - 34 {
                    Text(DayFormat.shortMonth(month.start, calendar: calendar)).fixedSize()
                        .position(x: x + 14, y: size.height - 8)
                }
            }
        }
        .type(.small).foregroundStyle(palette.inkSoft.color)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// The value, written over the point it belongs to.
    @ViewBuilder private func marker(_ spots: [CGPoint], size: CGSize) -> some View {
        if spots.indices.contains(shown), points.indices.contains(shown) {
            let spot = spots[shown]
            Text(label(points[shown])).type(.tab).foregroundStyle(palette.ink.color)
                // The same number stands above the chart at the reader's own size. Growing here, it would run off the edge.
                .fixedSize().dynamicTypeSize(...DynamicTypeSize.large)
                .position(x: min(max(spot.x, GraphPaper.left + 24), size.width - 36), y: max(spot.y - 20, 8))
                .opacity(growth)
        }
    }
}

/// The measured grid: five fine squares to a labelled line, a fine column for every week, a stronger one for every month.
struct GraphPaper: View {
    /// All as shares of the plot, from its lower left corner.
    let rows: [Double], labelled: [Double], columns: [Double], months: [Double]
    @Environment(\.palette) private var palette

    nonisolated static let left: CGFloat = 52, right: CGFloat = 18, bottom: CGFloat = 24

    nonisolated static func x(_ share: Double, width: CGFloat) -> CGFloat { left + (width - left - right) * share }
    nonisolated static func y(_ share: Double, height: CGFloat) -> CGFloat { (height - bottom) * (1 - share) }

    /// Before there is anything to plot.
    static let blank = GraphPaper(rows: (0...17).map { Double($0) / 17.4 }, labelled: [5, 10, 15].map { $0 / 17.4 },
                                  columns: (0...21).map { Double($0) / 21 }, months: [0.16, 0.37, 0.58, 0.8])

    var body: some View {
        Canvas { context, size in
            var fine = Path(), strong = Path()
            func row(_ share: Double, in path: inout Path) {
                let y = Self.y(share, height: size.height)
                path.addLines([CGPoint(x: Self.left, y: y), CGPoint(x: size.width, y: y)])
            }
            func column(_ share: Double, in path: inout Path) {
                let x = Self.x(share, width: size.width)
                path.addLines([CGPoint(x: x, y: 0), CGPoint(x: x, y: size.height - Self.bottom)])
            }
            rows.forEach { row($0, in: &fine) }
            columns.forEach { column($0, in: &fine) }
            labelled.forEach { row($0, in: &strong) }
            months.forEach { column($0, in: &strong) }
            context.stroke(fine, with: .color(palette.ink.color.opacity(palette.isBright ? 0.07 : 0.065)), lineWidth: 0.5)
            context.stroke(strong, with: .color(palette.ink.color.opacity(palette.isBright ? 0.17 : 0.16)), lineWidth: 0.5)
        }
        // The paper has no edge: it fades out at the top, where nothing is measured any more.
        .mask { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .init(x: 0.5, y: 0.16)) }
        .accessibilityHidden(true)
    }
}

/// The data. Sessions that set a record are hot.
private struct PlotMarks: View, Animatable {
    var growth: Double
    let positions: [CGPoint]
    let records: Set<Int>
    let focused: Int
    let isScrubbing: Bool
    let isBars: Bool
    @Environment(\.palette) private var palette

    nonisolated var animatableData: Double {
        get { growth }
        set { growth = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let floor = GraphPaper.y(0, height: size.height)
            if isScrubbing, positions.indices.contains(focused) {
                context.fill(Path(CGRect(x: positions[focused].x - 0.5, y: 0, width: 1, height: floor)), with: .color(palette.ink.color.opacity(0.45)))
            }
            if isBars { bars(in: context, floor: floor) } else { line(in: context, floor: floor) }
        }
        .allowsHitTesting(false)
    }

    private func bars(in context: GraphicsContext, floor: CGFloat) {
        for (index, position) in positions.enumerated() {
            let height = (floor - position.y) * growth, isLit = index == focused
            let rect = CGRect(x: position.x - 1.25, y: floor - height, width: 2.5, height: height)
            if records.contains(index) {
                let heat = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [Heat.color(palette.isBright ? 0.66 : 0.92), Heat.color(0.4)]),
                    startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: rect.maxY))
                glow(rect.insetBy(dx: -1.5, dy: 0), in: context)
                context.fill(Path(rect), with: heat)
            } else {
                context.fill(Path(rect), with: .color(palette.ink.color.opacity(isLit ? 1 : 0.42)))
            }
        }
    }

    private func line(in context: GraphicsContext, floor: CGFloat) {
        guard let first = positions.first, let last = positions.last else { return }
        var clipped = context
        clipped.clip(to: Path(CGRect(x: 0, y: -20, width: first.x + (last.x - first.x) * growth + 8 * growth, height: floor + 20)))
        var trace = Path()
        trace.addLines(positions)
        // The line lights the paper under it, a little.
        var under = trace
        under.addLine(to: CGPoint(x: last.x, y: floor))
        under.addLine(to: CGPoint(x: first.x, y: floor))
        under.closeSubpath()
        let top = positions.map(\.y).min() ?? 0
        clipped.fill(under, with: .linearGradient(Gradient(colors: [palette.ink.color.opacity(palette.isBright ? 0.08 : 0.11), palette.ink.color.opacity(0)]),
                                                  startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: floor)))
        clipped.stroke(trace, with: .color(palette.ink.color), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        for index in records where positions.indices.contains(index) && index != focused {
            dot(at: positions[index], radius: 2.75, isHot: true, in: clipped)
        }
        if positions.indices.contains(focused) { dot(at: positions[focused], radius: 5, isHot: records.contains(focused), in: clipped) }
    }

    private func dot(at point: CGPoint, radius: CGFloat, isHot: Bool, in context: GraphicsContext) {
        func circle(_ radius: CGFloat) -> CGRect { CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2) }
        if isHot { glow(circle(radius * 1.8), in: context) }
        context.fill(Path(ellipseIn: circle(radius + 2)), with: .color(palette.ground.color))
        context.fill(Path(ellipseIn: circle(radius)), with: .color(isHot ? Heat.color(palette.isBright ? 0.6 : 0.8) : palette.ink.color))
    }

    private func glow(_ rect: CGRect, in context: GraphicsContext) {
        var layer = context
        layer.addFilter(.blur(radius: 5))
        layer.fill(Path(roundedRect: rect, cornerRadius: min(rect.width, rect.height) / 2),
                   with: .color(Heat.color(0.6).opacity(palette.isBright ? 0.5 : 0.75)))
    }
}

/// Audio graph for VoiceOver.
private struct ProgressChartDescriptor: AXChartDescriptorRepresentable {
    let points: [ProgressPoint]
    let unit: WeightUnit

    func makeChartDescriptor() -> AXChartDescriptor {
        let values = points.map { Weight($0.kilograms, .kilograms).value(in: unit) }
        let dates = points.map { $0.date.formatted(date: .abbreviated, time: .omitted) }
        let x = AXCategoricalDataAxisDescriptor(title: "Session", categoryOrder: dates)
        let y = AXNumericDataAxisDescriptor(title: unit.name, range: (values.min() ?? 0)...max(values.max() ?? 1, 1),
                                            gridlinePositions: []) { "\(Int($0)) \(unit.symbol)" }
        let series = AXDataSeriesDescriptor(name: "Progress", isContinuous: true, dataPoints: zip(dates, values).map {
            AXDataPoint(x: $0, y: $1)
        })
        return AXChartDescriptor(title: "Progress", summary: nil, xAxis: x, yAxis: y, additionalAxes: [], series: [series])
    }
}

#Preview("Progress chart") {
    @Previewable @State var viewModel = ProgressViewModel(context: .demo())
    ProgressChart(points: viewModel.points, metric: .estimatedMax, focusedIndex: viewModel.scrubbedIndex, unit: .kilograms, calendar: .current,
                  label: { "\(Int($0.kilograms))" }, describe: { "\(Int($0.kilograms))" }, scrub: { viewModel.scrub(to: $0) })
        .frame(height: 300)
        .task { await viewModel.load() }
}
