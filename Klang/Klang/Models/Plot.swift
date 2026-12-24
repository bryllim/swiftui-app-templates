import Foundation

/// The vertical axis of a chart: what range it covers and which values get a line.
struct PlotScale: Hashable, Sendable {
    /// Values with a label, and the fine lines in between.
    let ticks: [Double], fineTicks: [Double]
    let low: Double, high: Double

    /// Bars are compared by length, so they have to start `fromZero`. A line is read by its slope, and from zero a
    /// year of training would look flat, so its floor sits just below the lowest point and the labels say so.
    init(points: [ProgressPoint], unit: WeightUnit, fromZero: Bool = false) {
        let values = points.map { Weight($0.kilograms, .kilograms).value(in: unit) }
        let top = values.max() ?? 1, bottom = fromZero ? 0 : values.min() ?? 0
        let spread = max(top - bottom, top * 0.05, 1)
        let step = Self.niceStep(spread * (fromZero ? 1.1 : 1.5) / 3)
        low = fromZero ? 0 : max(0, ((bottom - spread * 0.3) / step).rounded(.down) * step)
        high = top + spread * 0.2
        ticks = stride(from: low + (fromZero ? 0 : step), through: high, by: step).map { $0 }
        fineTicks = stride(from: low, through: high, by: step / 5).map { $0 }
    }

    /// Height above the floor, from 0 to 1.
    func share(of value: Double) -> Double { (value - low) / max(high - low, 0.001) }

    /// 1, 2, 2.5 or 5 times a power of ten: the steps people can read.
    static func niceStep(_ rough: Double) -> Double {
        guard rough > 0 else { return 1 }
        let magnitude = pow(10, floor(log10(rough)))
        return ([1, 2, 2.5, 5, 10].first { $0 * magnitude >= rough } ?? 10) * magnitude
    }
}

/// The horizontal axis. Time runs evenly, so a week off is a visible gap.
struct PlotCalendar: Hashable, Sendable {
    struct Month: Hashable, Sendable {
        let start: Date
        let share: Double
    }

    /// Where each week and each month begins, as a share of the width.
    let weeks: [Double]
    let months: [Month]
    private let from: Date, length: TimeInterval

    init(dates: [Date], calendar: Calendar) {
        let first = dates.first ?? .distantPast, last = dates.last ?? first
        // One session still needs some time around it.
        let length = max(last.timeIntervalSince(first), 14 * 86_400)
        let from = last.addingTimeInterval(-length)
        func starts(of unit: Calendar.Component) -> [Date] {
            var starts: [Date] = []
            var next = calendar.dateInterval(of: unit, for: from)?.end
            while let date = next, date <= last, starts.count < 600 {
                starts.append(date)
                next = calendar.date(byAdding: unit, value: 1, to: date)
            }
            return starts
        }
        func share(_ date: Date) -> Double { date.timeIntervalSince(from) / length }
        weeks = starts(of: .weekOfYear).map(share)
        months = starts(of: .month).map { Month(start: $0, share: share($0)) }
        (self.from, self.length) = (from, length)
    }

    func share(of date: Date) -> Double { min(max(date.timeIntervalSince(from) / length, 0), 1) }
}
