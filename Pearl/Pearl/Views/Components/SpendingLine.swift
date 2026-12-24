import Accessibility
import SwiftUI

/// The month as a line: what is left each day, against the plan. Slide along it to read any day.
/// The part under the finger lights up and the pearl rides the line to it.
struct SpendingLine: View {
    let series: MonthSeries
    let money: MoneyFormat
    let pace: MonthPace
    /// The day being read, or nil when the line is at rest.
    let readingDay: Day?
    let onRead: (Day) -> Void
    let onStep: (Int) -> Void
    let onRelease: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0
    /// Where the finger is, in points. The line follows this rather than the day, so nothing steps.
    @State private var finger: CGFloat?
    @State private var taps = 0

    var body: some View {
        GeometryReader { proxy in
            let layout = SpendingLayout(series: series, size: proxy.size)
            let cursor = finger ?? readingDay.map(layout.x) ?? layout.line.end.x
            SpendingDrawing(
                layout: layout, light: pace.mood.light, drawn: drawn,
                cursor: min(cursor, layout.line.end.x), focus: readingDay == nil ? 0 : 1
            )
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { tap in
                withAnimation(Motion.count.animation(reduced: reduceMotion)) { onRead(layout.day(at: tap.location.x)) }
                taps += 1
            })
            .onSidewaysDrag { drag in
                withAnimation(finger == nil ? Motion.touch.animation(reduced: reduceMotion) : nil) {
                    finger = min(max(drag.location.x, 0), layout.line.end.x)
                    onRead(layout.day(at: drag.location.x))
                }
            } ended: { _ in
                withAnimation(Motion.count.animation(reduced: reduceMotion)) {
                    finger = nil
                    onRelease()
                }
            }
        }
        .sensoryFeedback(Haptic.tick, trigger: readingDay) { _, new in new != nil }
        .onAppear {
            withAnimation(Motion.draw.animation(reduced: reduceMotion)) { drawn = 1 }
        }
        .task(id: taps) {
            // A tapped day stays long enough to be read, then the page returns to now.
            guard taps > 0 else { return }
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled, finger == nil else { return }
            withAnimation(Motion.count.animation(reduced: reduceMotion)) { onRelease() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Money left through \(series.month.name)")
        .accessibilityValue(spokenDay)
        .accessibilityHint("Swipe up or down to move a day at a time")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onStep(1)
            case .decrement: onStep(-1)
            @unknown default: break
            }
        }
        .accessibilityChartDescriptor(self)
    }
}

// MARK: - VoiceOver

extension SpendingLine: AXChartDescriptorRepresentable {
    nonisolated private var spokenDay: String {
        guard let point = readingDay.flatMap(series.point) ?? series.points.last else { return "" }
        let day = point.day.formatted(.dateTime.weekday(.wide).day().month(.wide))
        let level = "\(money.string(point.level.magnitude)) \(point.level.isNegative ? "over" : "left")"
        let plan = "\(money.string(point.ahead.magnitude)) \(point.ahead.isNegative ? "behind" : "ahead of") plan"
        return "\(day). \(level), \(plan)."
    }

    nonisolated func makeChartDescriptor() -> AXChartDescriptor {
        let major = Double(money.currency.minorPerMajor)
        let value = { (money: Money) in Double(money.minor) / major }
        let label = { (day: Day) in day.formatted(.dateTime.day().month(.abbreviated)) }
        let bounds = series.bounds
        let format = money
        return AXChartDescriptor(
            title: "Money left through \(series.month.name)",
            summary: spokenDay,
            xAxis: AXCategoricalDataAxisDescriptor(title: "Day", categoryOrder: series.month.days.map(label)),
            yAxis: AXNumericDataAxisDescriptor(
                title: "Everyday money left",
                range: value(bounds.low)...max(value(bounds.high), value(bounds.low) + 1),
                gridlinePositions: [0]
            ) { format.string(Money(Int($0 * major)), .whole) },
            series: [
                AXDataSeriesDescriptor(
                    name: "Left at the end of the day", isContinuous: true,
                    dataPoints: series.points.map { AXDataPoint(x: label($0.day), y: value($0.level)) }
                ),
                AXDataSeriesDescriptor(
                    name: "Plan", isContinuous: true,
                    dataPoints: series.points.map { AXDataPoint(x: label($0.day), y: value($0.planned)) }
                )
            ]
        )
    }
}

/// First day, today and last day, set under the places they mark.
struct SpendingAxis: View {
    let month: MonthKey
    let today: Day

    var body: some View {
        GeometryReader { proxy in
            let place = CGFloat(today.day) / CGFloat(month.dayCount) * proxy.size.width
            let isNearEdge = place < 72 || place > proxy.size.width - 72
            ZStack {
                Text(verbatim: "1").frame(maxWidth: .infinity, alignment: .leading).padding(.leading, Space.edge)
                Text(verbatim: String(month.dayCount)).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, Space.edge)
                if month == today.monthKey, !isNearEdge {
                    Text("Today").fixedSize().position(x: place, y: proxy.size.height / 2)
                }
            }
        }
        .typeStyle(.small, maximumScale: 1.5)
        .foregroundStyle(Palette.inkSoft)
        .frame(height: 20)
        .accessibilityHidden(true)
    }
}

#Preview("Line") {
    @Previewable @State var day: Day?
    let today = Day(2026, 5, 24)
    SpendingLine(
        series: MonthSeries(ledger: SeedLedger.make(today: today), month: today.monthKey, today: today),
        money: MoneyFormat(currency: .usd), pace: .ahead, readingDay: day,
        onRead: { day = min($0, today) }, onStep: { day = (day ?? today).adding(days: $0) }, onRelease: { day = nil }
    )
    .frame(height: 240)
    .frame(maxHeight: .infinity)
    .background(Palette.ground)
}
