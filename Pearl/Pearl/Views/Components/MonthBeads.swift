import SwiftUI

/// A month as pearls: one to a day, as large as the day was expensive, all lit by the same lamp at the
/// top of the page. Touch one, or slide across them, to read that day.
struct MonthBeads: View {
    let series: MonthSeries
    let money: MoneyFormat
    let selection: Day
    let onSelect: (Day) -> Void
    let onStep: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var width: CGFloat = 345

    private static let row: CGFloat = 54
    private var column: CGFloat { width / 7 }
    /// Room for the largest pearl and the ring round it.
    private var largest: CGFloat { min(column, Self.row) - 12 }
    private var firstWeekday: Int { Calendar.autoupdatingCurrent.firstWeekday }
    private var blanks: Int { (series.month.first.weekday - firstWeekday + 7) % 7 }
    private var rows: Int { (blanks + series.month.dayCount + 6) / 7 }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(weekdays, id: \.offset) { weekday in
                    Text(weekday.element).typeStyle(.small, maximumScale: 1.5).foregroundStyle(Palette.inkSoft).frame(maxWidth: .infinity)
                }
            }
            ZStack(alignment: .topLeading) {
                Color.clear
                ForEach(series.month.days) { day in bead(day).position(place(day)) }
                Circle()
                    .strokeBorder(Palette.ink, lineWidth: 1)
                    .frame(width: largest + 10, height: largest + 10)
                    .position(place(selection))
            }
            .frame(height: CGFloat(rows) * Self.row)
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { pick(at: $0.location) })
            .onSidewaysDrag { pick(at: $0.location) }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        }
        .sensoryFeedback(Haptic.tick, trigger: selection)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Spending by day in \(series.month.name)")
        .accessibilityValue(spoken)
        .accessibilityHint("Swipe up or down to move a day at a time")
        .accessibilityAdjustableAction { direction in onStep(direction == .increment ? 1 : -1) }
    }

    @ViewBuilder
    private func bead(_ day: Day) -> some View {
        if let point = series.point(on: day) {
            if point.spent > .zero {
                PearlMark(light: light(for: day), size: size(of: point.spent))
            } else if point.spent.isNegative {
                // More came back than went out: a space where a pearl would be.
                Circle().strokeBorder(Palette.inkSoft, lineWidth: 1).frame(width: 12, height: 12)
            } else {
                Circle().fill(Palette.inkSoft).frame(width: 4, height: 4)
            }
        } else {
            Circle().fill(Palette.ink.faded(0.2)).frame(width: 4, height: 4)
        }
    }

    // MARK: Layout

    /// Area stands for money, as it does for goals.
    private func size(of spent: Money) -> CGFloat {
        let highest = max(series.points.map(\.spent).max() ?? .zero, series.plannedShare)
        return max(largest * CGFloat(spent.fraction(of: highest)).squareRoot(), 9).rounded()
    }

    /// Pearls to the left are lit from their right and the other way about, since the lamp is between them.
    private func light(for day: Day) -> PearlLight {
        let column = (blanks + day.day - 1) % 7
        return PearlLight(x: (2.6 - Double(column)) * 0.26, y: -0.78, z: 0.5, key: 1, fill: 0.02, film: 1, rim: 0.1)
    }

    private func place(_ day: Day) -> CGPoint {
        let index = blanks + day.day - 1
        return CGPoint(x: (CGFloat(index % 7) + 0.5) * column, y: (CGFloat(index / 7) + 0.5) * Self.row)
    }

    private func pick(at point: CGPoint) {
        let column = min(max(Int(point.x / self.column), 0), 6)
        let row = min(max(Int(point.y / Self.row), 0), rows - 1)
        let number = min(max(row * 7 + column - blanks + 1, 1), series.month.dayCount)
        withAnimation(Motion.touch.animation(reduced: reduceMotion)) { onSelect(series.month.day(clamping: number)) }
    }

    private var weekdays: [(offset: Int, element: String)] {
        let symbols = Calendar.autoupdatingCurrent.veryShortStandaloneWeekdaySymbols
        return Array((0..<7).map { symbols[($0 + firstWeekday - 1) % 7] }.enumerated())
    }

    private var spoken: String {
        let date = selection.formatted(.dateTime.weekday(.wide).day().month(.wide))
        guard let point = series.point(on: selection) else { return date }
        return "\(date). \(money.string(point.spent.magnitude)) \(point.spent.isNegative ? "came back" : "spent")."
    }
}

#Preview("Beads") {
    @Previewable @State var day = Day(2026, 5, 24)
    MonthBeads(
        series: MonthSeries(ledger: SeedLedger.make(today: Day(2026, 5, 24)), month: MonthKey(year: 2026, month: 5), today: Day(2026, 5, 24)),
        money: MoneyFormat(currency: .usd), selection: day, onSelect: { day = $0 }, onStep: { day = day.adding(days: $0) }
    )
    .padding(Space.edge)
    .foregroundStyle(Palette.ink)
    .background(Palette.ground)
}
