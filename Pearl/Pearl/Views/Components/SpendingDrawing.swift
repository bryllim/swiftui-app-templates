import SwiftUI

/// Places a month on the chart: days across, money up.
struct SpendingLayout: Equatable {
    let series: MonthSeries
    let size: CGSize

    /// Clear space above and below, so the glow and the pearl are never cut off.
    private static let top: CGFloat = 26
    private static let bottom: CGFloat = 22

    var dayWidth: CGFloat { size.width / CGFloat(series.month.dayCount) }

    /// The end of a day. The month's first morning is x = 0.
    func x(_ day: Day) -> CGFloat { CGFloat(day.day) * dayWidth }

    func day(at x: CGFloat) -> Day {
        let index = min(max(Int((x / dayWidth).rounded()), 1), series.month.dayCount)
        return Day(series.month.year, series.month.month, index)
    }

    func y(_ money: Money) -> CGFloat {
        let bounds = series.bounds
        let span = CGFloat(max(bounds.high.minor - bounds.low.minor, 1))
        let height = size.height - Self.top - Self.bottom
        return size.height - Self.bottom - CGFloat(money.minor - bounds.low.minor) / span * height
    }

    /// Where the money runs out.
    var floor: CGFloat { y(.zero) }

    /// Runs through the end of every day. The small steps between ordinary days are eased, but never by
    /// more than the line's own width, so it is always over the true amount.
    var line: SmoothCurve {
        let exact = [CGPoint(x: 0, y: y(series.pool))] + series.points.map { CGPoint(x: x($0.day), y: y($0.level)) }
        guard exact.count > 2 else { return SmoothCurve(exact) }
        var eased = exact
        for _ in 0..<3 {
            let last = eased
            for index in 1..<eased.count - 1 {
                let average = (last[index - 1].y + 2 * last[index].y + last[index + 1].y) / 4
                eased[index].y = min(max(average, exact[index].y - 2.25), exact[index].y + 2.25)
            }
        }
        return SmoothCurve(eased)
    }
}

/// The line itself. Most of it is dim; light gathers where the pearl is.
struct SpendingDrawing: View, Animatable {
    let layout: SpendingLayout
    let light: PearlLight
    /// 0 to 1 as the line is drawn in from the left.
    var drawn: CGFloat
    /// Where the pearl is.
    var cursor: CGFloat
    /// 0 at rest, 1 while a day is being read.
    var focus: CGFloat
    @Environment(\.colorScheme) private var scheme

    init(layout: SpendingLayout, light: PearlLight, drawn: CGFloat, cursor: CGFloat, focus: CGFloat) {
        self.layout = layout
        self.light = light
        self.drawn = drawn
        self.cursor = cursor
        self.focus = focus
    }

    nonisolated var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(drawn, AnimatablePair(cursor, focus)) }
        set {
            drawn = newValue.first
            cursor = newValue.second.first
            focus = newValue.second.second
        }
    }

    private var place: CGFloat { cursor * drawn }

    var body: some View {
        let line = layout.line
        let point = CGPoint(x: place, y: line.y(at: place))
        ZStack {
            Canvas { context, _ in
                drawPlan(context)
                drawPool(context, line, point)
                drawLine(context, line, point)
                drawCursor(context)
            }
            PearlMark(light: light, size: 20)
                .position(point)
        }
    }

    // MARK: Parts

    private func drawPlan(_ context: GraphicsContext) {
        let plan = Path { path in
            path.move(to: CGPoint(x: 0, y: layout.y(max(layout.series.pool, .zero))))
            path.addLine(to: CGPoint(x: layout.size.width, y: layout.floor))
        }
        context.stroke(plan, with: .style(Palette.inkFaint), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [1, 5]))
        drawPlanName(context)
        guard layout.series.bounds.low.isNegative else { return }
        let floor = Path { path in
            path.move(to: CGPoint(x: 0, y: layout.floor))
            path.addLine(to: CGPoint(x: layout.size.width, y: layout.floor))
        }
        context.stroke(floor, with: .style(Palette.hairline), lineWidth: 1)
    }

    /// Named once, at the end nobody has reached yet. Late in the month the spending line needs the room.
    private func drawPlanName(_ context: GraphicsContext) {
        let start = layout.y(max(layout.series.pool, .zero))
        let name = context.resolve(
            Text("Plan").font(FontBook.font(TypeStyle.small.cut)).foregroundStyle(Palette.inkSoft)
        )
        let size = name.measure(in: layout.size)
        let x = layout.size.width - Space.edge
        guard place < x - size.width - 14 else { return }
        // Sits above the line, clear of it at the name's near end, where the line is highest.
        let near = layout.floor + (start - layout.floor) * (size.width + Space.edge) / layout.size.width
        context.draw(name, at: CGPoint(x: x, y: near - 5), anchor: .bottomTrailing)
    }

    /// Light spilling from the lit part of the line onto the space under it. It gives out on every
    /// side before it reaches an edge, so it never shows a shape of its own.
    private func drawPool(_ context: GraphicsContext, _ line: SmoothCurve, _ point: CGPoint) {
        let isOver = point.y > layout.floor + 1
        let end = line.end.x * drawn
        var area = trace(line, to: end)
        // On past the last day at the plan's slope, so the light closes round the pearl.
        let past: CGFloat = 80
        let slope = (layout.floor - layout.y(max(layout.series.pool, .zero))) / max(layout.size.width, 1)
        area.addLine(to: CGPoint(x: end + past, y: line.y(at: end) + slope * past))
        area.addLine(to: CGPoint(x: end + past, y: layout.size.height))
        area.addLine(to: CGPoint(x: 0, y: layout.size.height))
        area.closeSubpath()
        let strength = scheme == .dark ? 0.36 : 0.34
        let colour = (isOver ? Palette.over : Palette.blue).faded(strength)
        var context = context
        // Red belongs only under the line where the money ran out.
        if isOver { context.clip(to: Path(CGRect(x: 0, y: layout.floor, width: layout.size.width, height: layout.size.height - layout.floor + 60))) }
        context.addFilter(.blur(radius: 5))
        context.drawLayer { layer in
            layer.fill(area, with: .linearGradient(
                Gradient(stops: [0, 0.25, 0.5, 0.75, 1].map { .init(color: colour.faded(pow(1 - $0, 2)).color(scheme), location: $0) }),
                startPoint: CGPoint(x: 0, y: max(point.y - 24, 0)),
                endPoint: CGPoint(x: 0, y: min(point.y + 130, layout.size.height))
            ))
            layer.blendMode = .destinationIn
            let (left, right) = (point.x - 170 + 60 * focus, point.x + 70 + 30 * focus)
            layer.fill(Path(CGRect(origin: .zero, size: layout.size)), with: .linearGradient(
                Gradient(stops: (0...12).map { step in
                    let place = Double(step) / 12
                    return .init(color: .black.opacity(pow(sin(.pi * pow(place, 1.6)), 1.7)), location: place)
                }),
                startPoint: CGPoint(x: left, y: 0), endPoint: CGPoint(x: max(right, left + 1), y: 0)
            ))
        }
    }

    private func drawLine(_ context: GraphicsContext, _ line: SmoothCurve, _ point: CGPoint) {
        let path = trace(line, to: line.end.x * drawn)
        let everything = CGRect(origin: .zero, size: layout.size).insetBy(dx: -40, dy: -40)
        var above = context
        above.clip(to: Path(everything.divided(atDistance: layout.floor + 41, from: .minYEdge).slice))
        stroke(path, in: above, at: point, isOver: false)
        guard layout.series.bounds.low.isNegative else { return }
        var below = context
        below.clip(to: Path(everything.divided(atDistance: layout.floor + 41, from: .minYEdge).remainder))
        stroke(path, in: below, at: point, isOver: true)
    }

    private func stroke(_ path: Path, in context: GraphicsContext, at point: CGPoint, isOver: Bool) {
        let ink = isOver ? Palette.over : Palette.ink
        let dim = ink.faded(isOver ? 0.6 : 0.34).color(scheme)
        let round = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
        // While a day is read, everything after it steps back.
        let width = max(layout.size.width, 1)
        let now = min(point.x / width, 0.999)
        context.stroke(path, with: .linearGradient(
            Gradient(stops: [
                .init(color: dim.opacity(0.35), location: 0), .init(color: dim, location: now * 0.6), .init(color: dim, location: now),
                .init(color: dim.opacity(1 - 0.55 * focus), location: min(now + 0.1, 1))
            ]),
            startPoint: .zero, endPoint: CGPoint(x: width, y: 0)
        ), style: round)

        // At rest the light trails off a long way behind the pearl. Under a finger it draws in tight.
        let behind = 170 - 90 * focus
        let ahead: CGFloat = 38
        let split = behind / (behind + ahead)
        func lit(_ strength: Double, core: Tone = Palette.ink) -> GraphicsContext.Shading {
            let colours: [(Tone, Double, CGFloat)] = isOver
                ? [(Palette.over, 0, 0), (Palette.over, 1, split), (Palette.over, 0, 1)]
                : [
                    (Palette.rose, 0, 0), (Palette.rose, 0.55, split * 0.42), (Palette.blue, 0.85, split * 0.72),
                    (core, 1, split * 0.94), (core, 1, split), (Palette.green, 0.5, split + (1 - split) * 0.5),
                    (Palette.green, 0, 1)
                ]
            return .linearGradient(
                Gradient(stops: colours.map { .init(color: $0.0.faded($0.1 * strength).color(scheme), location: $0.2) }),
                startPoint: CGPoint(x: point.x - behind, y: 0), endPoint: CGPoint(x: point.x + ahead, y: 0)
            )
        }
        for (width, blur, strength) in [(CGFloat(9), CGFloat(12), 0.75), (5, 4, 0.6)] {
            var glow = context
            glow.addFilter(.blur(radius: blur))
            // Ink is light in a dark room. On white it would glow like a smudge, so blue stands in.
            let isDark = scheme == .dark
            glow.stroke(path, with: lit(isDark ? strength : strength * 0.7, core: isDark ? Palette.ink : Palette.blue), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        context.stroke(path, with: lit(1), style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
    }

    private func drawCursor(_ context: GraphicsContext) {
        guard focus > 0.01 else { return }
        let ink = Palette.ink.faded(0.8 * focus).color(scheme)
        let height = layout.size.height
        context.fill(
            Path(CGRect(x: place - 0.5, y: 0, width: 1, height: height)),
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: ink.opacity(0), location: 0), .init(color: ink, location: 0.14),
                    .init(color: ink, location: 0.82), .init(color: ink.opacity(0), location: 1)
                ]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: height)
            )
        )
    }

    private func trace(_ line: SmoothCurve, to end: CGFloat) -> Path {
        var path = Path()
        let places = Array(stride(from: 0, to: max(end, 0.1), by: 2)) + [end]
        path.addLines(places.map { CGPoint(x: $0, y: line.y(at: $0)) })
        return path
    }
}
