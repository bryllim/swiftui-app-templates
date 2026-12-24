import SwiftUI

/// Where twelve weeks sit: a curve with one point a week, and under each point the seven
/// days that made it.
struct CurveLayout: Hashable, Sendable {
    var width: CGFloat
    var weeks: Int

    static let curveHeight: CGFloat = 168
    static let rowHeight: CGFloat = 21
    /// Between the foot of the curve and the first row of days.
    static let gap: CGFloat = 22
    static var gridTop: CGFloat { curveHeight + gap }
    static var height: CGFloat { gridTop + rowHeight * 7 }
    /// The disc at the end of the curve.
    static let disc: CGFloat = 34

    var column: CGFloat { width / CGFloat(max(weeks, 1)) }

    func x(ofWeek week: Int) -> CGFloat { (CGFloat(week) + 0.5) * column }

    func y(ofBrightness value: Double) -> CGFloat {
        let top = Self.disc / 2 + 6
        return top + (Self.curveHeight - top - 6) * (1 - value)
    }

    func center(ofDay day: Int, inWeek week: Int) -> CGPoint {
        CGPoint(x: x(ofWeek: week), y: Self.gridTop + (CGFloat(day) + 0.5) * Self.rowHeight)
    }

    func week(at x: CGFloat) -> Int { min(max(Int((x / max(column, 1)).rounded(.down)), 0), weeks - 1) }

    /// Nil above the days, where a finger picks a week and keeps its weekday.
    func day(at y: CGFloat) -> Int? {
        y < Self.gridTop - 6 ? nil : min(max(Int(((y - Self.gridTop) / Self.rowHeight).rounded(.down)), 0), 6)
    }

    /// The points to join, split wherever weeks are missing.
    func runs(_ values: [Double?]) -> [[CGPoint]] {
        values.enumerated().reduce(into: [[]]) { runs, item in
            if let value = item.element {
                runs[runs.count - 1].append(CGPoint(x: x(ofWeek: item.offset), y: y(ofBrightness: value)))
            } else if runs.last?.isEmpty == false {
                runs.append([])
            }
        }
        .filter { !$0.isEmpty }
    }
}

/// A smooth line through points that never swings past them: a week that was full must
/// not look fuller than full.
struct CurveLine: Shape {
    var points: [CGPoint]
    /// Closes the shape down to this height, to fill the space under the line.
    var floor: CGFloat?

    func path(in rect: CGRect) -> Path {
        guard let first = points.first, let last = points.last else { return Path() }
        var path = Path()
        path.move(to: first)
        let slopes = Self.slopes(points)
        for index in points.indices.dropFirst() {
            let (from, to) = (points[index - 1], points[index])
            let third = (to.x - from.x) / 3
            path.addCurve(to: to, control1: CGPoint(x: from.x + third, y: from.y + slopes[index - 1] * third),
                          control2: CGPoint(x: to.x - third, y: to.y - slopes[index] * third))
        }
        if let floor {
            path.addLine(to: CGPoint(x: last.x, y: floor))
            path.addLine(to: CGPoint(x: first.x, y: floor))
            path.closeSubpath()
        }
        return path
    }

    /// Flat at every peak and dip, and nowhere steeper than its gentler side allows.
    private static func slopes(_ points: [CGPoint]) -> [CGFloat] {
        guard points.count > 1 else { return points.map { _ in 0 } }
        let steps = zip(points, points.dropFirst()).map { ($1.y - $0.y) / max($1.x - $0.x, 0.001) }
        return points.indices.map { index in
            guard index > 0 else { return steps[0] }
            guard index < steps.count else { return steps[steps.count - 1] }
            let (before, after) = (steps[index - 1], steps[index])
            return before * after <= 0 ? 0 : 2 * before * after / (before + after)
        }
    }
}

/// A habit's light over twelve weeks. The line rises and brightens with how much of each
/// week was done, and ends in the habit's own disc as it is today.
struct LightCurve: View {
    var content: HabitDetailContent
    var focused: Day?
    var onFocus: (Day) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @State private var width: CGFloat = 345
    @State private var reveal: Double = 0

    /// The least room the names of the months take.
    static let monthHeight: CGFloat = 16

    private var layout: CurveLayout { CurveLayout(width: width, weeks: content.weeks.count) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                marker
                ForEach(Array(layout.runs(content.weeks.map(\.brightness)).enumerated()), id: \.offset) { line($0.element) }
                    .opacity(content.isPaused ? 0.55 : 1)
                SettledDisc(diameter: CurveLayout.disc, warmth: content.warmth, level: content.progress, filling: .phase)
                    .position(end)
                    .opacity(reveal)
                days
            }
            .frame(height: CurveLayout.height)
            .contentShape(.rect)
            .onTapGesture { focus(at: $0) }
            .onSidewaysDrag { focus(at: $0.location) }
            months
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .onAppear { withAnimation(environment.motion(.easeInOut(duration: 0.9))) { reveal = 1 } }
    }

    /// Where the curve has got to, or its floor when there is nothing to draw yet.
    private var end: CGPoint {
        let index = content.weeks.lastIndex { $0.brightness != nil }
        let value = index.flatMap { content.weeks[$0].brightness } ?? 0
        return CGPoint(x: layout.x(ofWeek: index ?? content.weeks.count - 1), y: layout.y(ofBrightness: value))
    }

    // MARK: The line

    private func line(_ points: [CGPoint]) -> some View {
        let light = palette.temperature(content.warmth)
        let glow = palette.isDark ? light.glow : light.limb
        let core = palette.isDark ? light.core : light.glow
        return ZStack {
            CurveLine(points: points, floor: CurveLayout.curveHeight + 10)
                .fill(shade(glow, points, from: 0.03, to: palette.isDark ? 0.34 : 0.5, fadesOut: true))
                .mask { fall }
                .opacity(reveal)
            CurveLine(points: points).trim(from: 0, to: reveal)
                .stroke(shade(glow, points, from: 0.05, to: 0.9), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                .blur(radius: 9)
            CurveLine(points: points).trim(from: 0, to: reveal)
                .stroke(shade(core, points, from: 0.3, to: 1), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }

    /// Light thins out below the line, so the fill has no floor.
    private var fall: some View {
        LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.4), location: 0.35),
                               .init(color: .black.opacity(0.1), location: 0.7), .init(color: .clear, location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: CurveLayout.curveHeight + 10)
            .frame(maxHeight: .infinity, alignment: .top)
    }

    /// Along the line, as bright as each week was. The fill also fades out at its first and
    /// last week, or it would end in a wall.
    private func shade(_ color: Pigment, _ points: [CGPoint], from low: Double, to high: Double, fadesOut: Bool = false) -> LinearGradient {
        guard let first = points.first?.x, let last = points.last?.x, last > first else {
            return LinearGradient(colors: [color.opacity(high).color], startPoint: .leading, endPoint: .trailing)
        }
        let (floor, top) = (layout.y(ofBrightness: 0), layout.y(ofBrightness: 1))
        let stops = points.map { point in
            let value = Double((floor - point.y) / (floor - top))
            let isEnd = point.x == first || point.x == last
            let strength = fadesOut && isEnd ? 0 : low + (high - low) * value * value
            return Gradient.Stop(color: color.opacity(strength).color, location: point.x / width)
        }
        return LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
    }

    // MARK: The days

    private var place: (week: Int, day: Int)? {
        guard let focused, let first = content.weeks.first?.start else { return nil }
        let offset = focused - first
        return offset >= 0 && offset / 7 < content.weeks.count ? (offset / 7, offset % 7) : nil
    }

    @ViewBuilder
    private var marker: some View {
        if let place {
            let point = layout.center(ofDay: place.day, inWeek: place.week)
            Rectangle().fill(LinearGradient(colors: [palette.text.opacity(0).color, palette.text.opacity(0.28).color],
                                            startPoint: .top, endPoint: .bottom))
                .frame(width: 1, height: CurveLayout.gridTop - 6)
                .offset(x: point.x - 0.5)
        }
    }

    private var days: some View {
        Canvas { context, _ in
            let light = palette.temperature(content.warmth)
            let lit = palette.isDark ? light.face : light.limb.mixed(with: light.glow, by: 0.5)
            for (week, item) in content.weeks.enumerated() {
                for (day, entry) in item.days.enumerated() {
                    let center = layout.center(ofDay: day, inWeek: week)
                    let isFocused = place.map { $0 == (week, day) } ?? false
                    if isFocused { context.stroke(circle(center, 17), with: .color(palette.text.color), lineWidth: 1) }
                    if entry.progress > 0 {
                        context.fill(circle(center, 8), with: .color(lit.opacity(0.35 + 0.65 * entry.progress).color))
                    } else {
                        let isMissed = entry.mark == .missed || entry.mark == .open
                        context.fill(circle(center, isMissed ? 4 : 2), with: .color(palette.outline.opacity(isMissed ? 1 : 0.6).color))
                    }
                }
            }
        }
        .frame(height: CurveLayout.height)
    }

    /// Named under the first week that begins in each month.
    private var months: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(content.weeks.enumerated()), id: \.element.id) { index, week in
                if index > 0, week.start.startOfMonth != content.weeks[index - 1].start.startOfMonth {
                    Text(Wording.shortMonth(week.start)).textStyle(.small).foregroundStyle(palette.textQuiet.color)
                        .fixedSize()
                        .frame(width: 60)
                        .offset(x: layout.x(ofWeek: index) - 30)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: Self.monthHeight, alignment: .topLeading)
    }

    private func circle(_ center: CGPoint, _ diameter: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter))
    }

    private func focus(at point: CGPoint) {
        guard let first = content.weeks.first?.start else { return }
        let day = first + layout.week(at: point.x) * 7 + (layout.day(at: point.y) ?? place?.day ?? 0)
        guard day != focused, day <= content.today || focused != content.today else { return }
        haptics?.tick()
        onFocus(day)
    }
}
