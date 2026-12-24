import Foundation

/// How a few weeks of focus fall over the hours of the day.
struct HourPattern: Hashable, Sendable {
    /// Minutes given in each hour of the day, over the whole period.
    var minutes: [Double]
    /// How many days the period has.
    var days: Int

    var total: Double { minutes.reduce(0, +) }
    var isEmpty: Bool { total <= 0 }

    /// Minutes in an hour on an average day.
    func average(_ hour: Int) -> Double { minutes[hour] / Double(max(days, 1)) }

    /// The hours worth showing: a working day at least, wider if someone focuses outside it.
    var shown: ClosedRange<Int> {
        let used = minutes.indices.filter { minutes[$0] > 0 }
        return min(used.first ?? 7, 7)...max(used.last ?? 20, 20)
    }

    /// The hour the best two in a row begin with. The earlier pair wins a tie.
    var best: Int? {
        guard !isEmpty else { return nil }
        var found = 0
        for hour in 0..<23 where minutes[hour] + minutes[hour + 1] > minutes[found] + minutes[found + 1] + 0.001 { found = hour }
        return found
    }
}

extension HourPattern {
    /// The busier of the best two hours.
    var peak: Int? { best.map { minutes[$0 + 1] > minutes[$0] ? $0 + 1 : $0 } }

    /// An hour evened out a little with the ones beside it, for drawing. The numbers people read are never this.
    func eased(_ hour: Int) -> Double {
        let before = hour > 0 ? average(hour - 1) : average(hour), after = hour < 23 ? average(hour + 1) : average(hour)
        return average(hour) * 0.56 + (before + after) * 0.22
    }
}

extension Ledger {
    /// Shares a session's minutes out over the hours it ran through. Pauses are spread evenly along it,
    /// since when they happened is not kept.
    func hours(from first: Day, through last: Day) -> HourPattern {
        var minutes = [Double](repeating: 0, count: 24)
        guard first <= last else { return HourPattern(minutes: minutes, days: 0) }
        for session in (first.number...last.number).flatMap({ sessions(on: Day(number: $0)) }) {
            let span = session.endedAt.timeIntervalSince(session.startedAt)
            guard span > 0, session.focused > 0 else { continue }
            let share = min(session.focused / span, 1)
            var from = session.startedAt
            while from < session.endedAt {
                // Asked of the calendar, because an hour is lost or repeated twice a year.
                let next = calendar.dateInterval(of: .hour, for: from)?.end ?? session.endedAt
                let to = min(max(next, from.addingTimeInterval(1)), session.endedAt)
                minutes[calendar.component(.hour, from: from)] += to.timeIntervalSince(from) * share / 60
                from = to
            }
        }
        return HourPattern(minutes: minutes, days: last - first + 1)
    }

    /// The weekday with the most minutes on an average one, and how many. 0 is Monday.
    func bestWeekday(from first: Day, through last: Day) -> (weekday: Int, minutes: Int)? {
        var totals = [Int](repeating: 0, count: 7), counts = totals
        for number in first.number...max(last.number, first.number) {
            let day = Day(number: number)
            totals[day.weekday] += minutes(on: day)
            counts[day.weekday] += 1
        }
        let averages = totals.indices.map { counts[$0] > 0 ? totals[$0] / counts[$0] : 0 }
        guard let best = averages.indices.max(by: { averages[$0] < averages[$1] }), averages[best] > 0 else { return nil }
        return (best, averages[best])
    }
}
