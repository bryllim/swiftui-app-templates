import Foundation

/// When the sun comes up and goes down for someone on the move.
enum Daylight {
    struct Change: Hashable, Sendable { var date: Date, isRise: Bool }

    /// The sun counts as down once it is this far under the horizon, which allows for its width and the air's bending of light.
    static let horizon = -0.833

    static func changes(from start: Date, to end: Date, along item: TripItem) -> [Change] {
        guard let from = Atlas.place(item.from)?.point else { return [] }
        let way = GreatCircle(from: from, to: Atlas.place(item.to)?.point ?? from), length = max(end.timeIntervalSince(start), 1)
        return changes(from: start, to: end) { date in way.point(at: item.kind.isTravel ? date.timeIntervalSince(start) / length : 0) }
    }

    /// Looks every ten minutes, then narrows each change down to the second.
    static func changes(from start: Date, to end: Date, at place: (Date) -> GeoPoint) -> [Change] {
        func height(_ date: Date) -> Double { Sunlight(at: date).altitude(at: place(date)) - horizon }
        var found: [Change] = [], date = start, before = height(start)
        while date < end {
            let next = min(date.addingTimeInterval(600), end), after = height(next)
            if (before < 0) != (after < 0) {
                var low = date, high = next
                while high.timeIntervalSince(low) > 1 {
                    let middle = low.addingTimeInterval(high.timeIntervalSince(low) / 2)
                    if (height(middle) < 0) == (before < 0) { low = middle } else { high = middle }
                }
                found.append(Change(date: high, isRise: after >= 0))
            }
            (date, before) = (next, after)
        }
        return found
    }

    /// Seconds of it that are dark.
    static func darkness(from start: Date, to end: Date, along item: TripItem) -> TimeInterval {
        let changes = changes(from: start, to: end, along: item), from = Atlas.place(item.from)?.point ?? GeoPoint(latitude: 0, longitude: 0)
        var isDark = Sunlight(at: start).altitude(at: from) < horizon, since = start, total = 0.0
        for change in changes {
            if isDark { total += change.date.timeIntervalSince(since) }
            (isDark, since) = (!change.isRise, change.date)
        }
        return total + (isDark ? end.timeIntervalSince(since) : 0)
    }
}

extension Trip {
    /// The journey under way at an instant, or the last one finished before it.
    private func journey(at date: Date) -> TripItem? {
        ordered.last { $0.kind.isTravel && $0.start.date <= date }
    }

    /// Where on Earth the traveller is, on the way as well as between journeys.
    func whereabouts(at date: Date) -> GeoPoint {
        let start = Atlas.place(home)?.point ?? GeoPoint(latitude: 0, longitude: 0)
        guard let last = journey(at: date), let from = Atlas.place(last.from), let to = Atlas.place(last.to) else { return start }
        guard last.end.date > date, last.duration > 0 else { return to.point }
        return GreatCircle(from: from.point, to: to.point).point(at: date.timeIntervalSince(last.start.date) / last.duration)
    }

    /// The city whose clock is being kept.
    func city(at date: Date) -> String {
        guard let last = journey(at: date) else { return Atlas.place(home)?.city ?? "" }
        return Atlas.place(last.end.date <= date ? last.to : last.from)?.city ?? ""
    }
}
