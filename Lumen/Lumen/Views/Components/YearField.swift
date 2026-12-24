import SwiftUI

/// Where each day of a year sits: two weeks to a row, so every column is one weekday.
struct YearGrid: Hashable, Sendable {
    var size: CGSize
    var count: Int

    static let columns = 14
    /// Room at the left for the names of the months.
    static let gutter: CGFloat = 34

    var rows: Int { max((count + Self.columns - 1) / Self.columns, 1) }
    var cell: CGSize {
        CGSize(width: max(size.width - Self.gutter, 0) / CGFloat(Self.columns), height: size.height / CGFloat(rows))
    }

    func center(of index: Int) -> CGPoint {
        CGPoint(x: Self.gutter + (CGFloat(index % Self.columns) + 0.5) * cell.width,
                y: (CGFloat(index / Self.columns) + 0.5) * cell.height)
    }

    /// The nearest day, wherever the finger is.
    func index(at point: CGPoint) -> Int {
        let column = min(max(Int(((point.x - Self.gutter) / max(cell.width, 1)).rounded(.down)), 0), Self.columns - 1)
        let row = min(max(Int((point.y / max(cell.height, 1)).rounded(.down)), 0), rows - 1)
        return min(row * Self.columns + column, count - 1)
    }
}

/// A year of points of light, each as bright as its day. Under a finger they swell, the
/// way things do beneath a lens, so that one can be picked out from the crowd.
struct YearField: View {
    var days: [DaySummary]
    var today: Day
    var selected: Day?
    var onSelect: (Day?) -> Void

    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @State private var focus = CGPoint.zero
    @State private var isTouched = false
    /// What was being read when the finger came down. Touching it again puts it away.
    @State private var before: Day?

    var body: some View {
        GeometryReader { proxy in
            let grid = YearGrid(size: proxy.size, count: days.count)
            YearDots(days: days, today: today, selected: selected, grid: grid, focus: focus, lens: isTouched ? 1 : 0)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { follow($0, grid: grid) }
                    .onEnded { value in
                        withAnimation(environment.motion(Motion.settle)) { isTouched = false }
                        if selected == before, hypot(value.translation.width, value.translation.height) < 8 { onSelect(nil) }
                    })
        }
    }

    private func follow(_ value: DragGesture.Value, grid: YearGrid) {
        if isTouched {
            withAnimation(environment.motion(Motion.follow)) { focus = value.location }
        } else {
            before = selected
            focus = value.location
            withAnimation(environment.motion(Motion.settle)) { isTouched = true }
        }
        let day = min(days[grid.index(at: value.location)].day, max(today, days[0].day))
        guard day != selected else { return }
        haptics?.tick()
        onSelect(day)
    }
}

private struct YearDots: View, Animatable {
    var days: [DaySummary]
    var today: Day
    var selected: Day?
    var grid: YearGrid
    var focus: CGPoint
    /// 0 with no finger down, 1 with the lens fully open.
    var lens: CGFloat

    @Environment(\.palette) private var palette

    nonisolated var animatableData: AnimatablePair<CGFloat, CGPoint.AnimatableData> {
        get { .init(lens, focus.animatableData) }
        set {
            lens = newValue.first
            focus.animatableData = newValue.second
        }
    }

    var body: some View {
        Canvas { context, _ in
            let unit = min(grid.cell.width, grid.cell.height, 24)
            for (index, day) in days.enumerated() { draw(day, at: grid.center(of: index), unit: unit, in: &context) }
            for (index, day) in days.enumerated() where day.day == day.day.startOfMonth {
                let name = Text(Wording.shortMonth(day.day)).font(Font(Typeface.figtree.font(size: 12, weight: 400)))
                    .foregroundStyle(palette.textQuiet.color)
                context.draw(name, at: CGPoint(x: 0, y: grid.center(of: index).y), anchor: .leading)
            }
        }
        // Everything here is only light; the reading above says what it means.
        .accessibilityHidden(true)
    }

    private func draw(_ day: DaySummary, at center: CGPoint, unit: CGFloat, in context: inout GraphicsContext) {
        let distance = hypot(center.x - focus.x, center.y - focus.y)
        let swell = 1 + 0.9 * lens * exp(-distance * distance / 1_100)
        let isSelected = day.day == selected
        if day.day == today || isSelected {
            let ring = unit * (isSelected ? 0.86 : 0.76) * swell
            context.stroke(circle(center, ring), with: .color((isSelected ? palette.text : palette.outline).color), lineWidth: 1)
        }
        guard day.brightness > 0 else {
            // Days still to come are fainter than days that stayed dark.
            let isAhead = day.day > today || day.due == 0
            context.fill(circle(center, unit * (isAhead ? 0.09 : 0.15) * swell), with: .color(palette.outline.opacity(isAhead ? 0.6 : 0.95).color))
            return
        }
        let light = palette.temperature(day.warmth)
        let level = day.brightness
        let glow = palette.isDark ? light.glow : light.limb
        // Steep, so that full days stand out from good ones, and short, so that a run of
        // them stays a row of lights and does not melt into one patch.
        let shine = pow(level, 4)
        let reach = unit * 0.52 * swell
        context.fill(circle(center, reach * 2), with: .radialGradient(
            Gradient(colors: [glow.opacity(0.6 * shine).color, glow.opacity(0.13 * shine).color, glow.opacity(0).color]),
            center: center, startRadius: unit * 0.12, endRadius: reach))
        let color = palette.isDark ? light.face.mixed(with: light.core, by: level * 0.5) : light.limb.mixed(with: light.glow, by: 0.55)
        context.fill(circle(center, unit * (0.16 + 0.22 * level) * swell), with: .color(color.opacity(0.2 + 0.8 * level * level).color))
    }

    private func circle(_ center: CGPoint, _ diameter: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter))
    }
}
