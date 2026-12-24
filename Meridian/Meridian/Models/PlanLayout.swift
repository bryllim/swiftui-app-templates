import Foundation

/// A trip laid out down the page: to scale while something happens, folded while nothing does.
///
/// Every instant of the trip has a height and every height has an instant, so the night behind, the line for
/// now and an item being dragged all read from the same ruler.
struct PlanLayout: Hashable, Sendable {
    struct Entry: Hashable, Sendable, Identifiable {
        enum Kind: Hashable, Sendable {
            case day(Day, city: String)
            case item(TripItem, note: PlanNote?, lane: Int)
            case checkout(TripItem)
            /// The clock is different where this journey ends.
            case clockChange(TripItem)
            case idle(hours: Double)
            /// A day in the trip with nothing planned on it.
            case free(Day)
        }

        var id: String
        var kind: Kind
        var top: Double
        var height: Double
        var bottom: Double { top + height }
    }

    /// One place on the ruler. Between two of them time runs evenly.
    private struct Knot: Hashable, Sendable { var date: Date, y: Double }

    struct Tick: Hashable, Sendable {
        var y: Double
        /// The hour on the local clock.
        var hour: Int
    }

    /// The nights spent somewhere, from check-in to check-out.
    struct Stay: Hashable, Sendable, Identifiable {
        var id: TripItem.ID
        var top: Double
        var bottom: Double
    }

    /// Where the scale changes, so that the ruler can show a break instead of quietly lying about lengths.
    struct Break: Hashable, Sendable { var y: Double, item: TripItem.ID? }

    /// A journey across time zones, with the clock it leaves beside the clock it arrives by.
    struct Crossing: Hashable, Sendable, Identifiable {
        var id: TripItem.ID
        var top: Double
        var bottom: Double
        /// The destination's hours, on the far side of the bar from the ruler's own.
        var ticks: [Tick]
        /// Sunrises and sunsets seen on the way.
        var suns: [Sun]
    }

    struct Sun: Hashable, Sendable {
        var y: Double
        var date: Date
        var isRise: Bool
    }

    private(set) var entries: [Entry] = []
    private(set) var breaks: [Break] = []
    private(set) var crossings: [Crossing] = []
    private(set) var ticks: [Tick] = []
    private(set) var stays: [Stay] = []
    /// Daylight, 0 to 1, at even steps down the page.
    private(set) var daylight: [Double] = []
    private(set) var height = 0.0
    static let daylightStep = 6.0
    private var knots: [Knot] = []

    init(_ trip: Trip, metrics: PlanMetrics = PlanMetrics()) {
        let items = trip.ordered, notes = Connections.check(trip)
        guard let start = trip.start, let end = trip.end else { return }
        var builder = Builder(trip: trip, metrics: metrics, clock: start.date)
        builder.open(start)
        let checkouts = items.filter { $0.kind == .stay }
        var steps: [(date: Date, isCheckout: Bool, item: TripItem)] = items.map { ($0.start.date, false, $0) } + checkouts.map { ($0.end.date, true, $0) }
        // Leaving one bed comes before anything else at the same minute.
        steps.sort { ($0.date, $0.isCheckout ? 0 : 1) < ($1.date, $1.isCheckout ? 0 : 1) }
        for step in steps { builder.add(step.item, isCheckout: step.isCheckout, note: notes[step.item.id]) }
        builder.finish(end)
        (entries, knots, height, breaks) = (builder.entries, builder.knots, builder.y, builder.breaks)
        stays = checkouts.compactMap { stay in
            guard let top = entries.first(where: { $0.id == "item-\(stay.id)" }), let end = entries.first(where: { $0.id == "out-\(stay.id)" }) else { return nil }
            return Stay(id: stay.id, top: top.top, bottom: end.top + 11)
        }
        ticks = Self.ticks(knots) { trip.zone(at: $0) }
        crossings = items.filter { $0.kind.isTravel && $0.clockChange != 0 && $0.duration > 0 }.compactMap(crossing)
        daylight = stride(from: 0, through: height + Self.daylightStep, by: Self.daylightStep).map { y in
            guard let date = date(at: y) else { return 1 }
            return Sunlight(at: date).daylight(at: trip.whereabouts(at: date))
        }
    }

    /// How far down the page an instant is.
    func y(at date: Date) -> Double? {
        guard let first = knots.first, let last = knots.last, date >= first.date, date <= last.date else { return nil }
        // Where the page stands still for a heading, the instant belongs below it.
        guard let index = knots.lastIndex(where: { $0.date <= date }), index + 1 < knots.count else { return last.y }
        let a = knots[index], b = knots[index + 1], span = b.date.timeIntervalSince(a.date)
        return span > 0 ? a.y + (b.y - a.y) * date.timeIntervalSince(a.date) / span : b.y
    }

    /// The instant at a height.
    func date(at y: Double) -> Date? {
        guard let first = knots.first, let last = knots.last else { return nil }
        guard y > first.y else { return first.date }
        guard let index = knots.lastIndex(where: { $0.y <= y }), index + 1 < knots.count else { return last.date }
        let a = knots[index], b = knots[index + 1], span = b.y - a.y
        return a.date.addingTimeInterval(span > 0 ? b.date.timeIntervalSince(a.date) * (y - a.y) / span : 0)
    }

    /// The hours of a journey by the clock at its far end, and what the sun does on the way.
    private func crossing(_ item: TripItem) -> Crossing? {
        guard let entry = entries.first(where: { $0.id == "item-\(item.id)" }) else { return nil }
        let own = knots.filter { $0.date >= item.start.date && $0.date <= item.end.date && $0.y >= entry.top && $0.y <= entry.bottom }
        let suns = Daylight.changes(from: item.start.date, to: item.end.date, along: item).compactMap { change in
            y(at: change.date).map { Sun(y: $0, date: change.date, isRise: change.isRise) }
        }
        return Crossing(id: item.id, top: entry.top, bottom: entry.bottom, ticks: Self.ticks(own) { _ in item.end.zone }, suns: suns)
    }

    private static func ticks(_ knots: [Knot], zone: (Date) -> TimeZone) -> [Tick] {
        var ticks: [Tick] = []
        for (a, b) in zip(knots, knots.dropFirst()) where b.date > a.date && b.y > a.y {
            let offset = Double(zone(a.date).secondsFromGMT(for: a.date))
            var hour = ((a.date.timeIntervalSince1970 + offset) / 3_600).rounded(.up)
            while hour * 3_600 - offset < b.date.timeIntervalSince1970 {
                let share = (hour * 3_600 - offset - a.date.timeIntervalSince1970) / b.date.timeIntervalSince(a.date)
                ticks.append(Tick(y: a.y + (b.y - a.y) * share, hour: ((Int(hour) % 24) + 24) % 24))
                hour += 1
            }
        }
        return ticks
    }

    /// Walks through the trip once, laying each thing under the last.
    private struct Builder {
        let trip: Trip
        let metrics: PlanMetrics
        var entries: [Entry] = []
        var knots: [Knot] = []
        var breaks: [Break] = []
        var y = 0.0
        /// The latest instant laid out so far.
        var clock: Date
        private var day: Day?
        /// Nothing more is planned, so what is left of a day with only its heading is a day with nothing on it.
        private var isLast = false

        init(trip: Trip, metrics: PlanMetrics, clock: Date) { (self.trip, self.metrics, self.clock) = (trip, metrics, clock) }

        mutating func open(_ moment: Moment) { openDay(moment.day, at: moment) }

        /// Goes on to the end of the trip, through any days after the last thing planned.
        mutating func finish(_ moment: Moment) {
            isLast = true
            idle(until: moment.date)
            if case .day? = entries.last?.kind { free() }
        }

        mutating func add(_ item: TripItem, isCheckout: Bool, note: PlanNote?) {
            let start = isCheckout ? item.end : item.start
            if start.date < clock, !entries.isEmpty {
                return overlap(item, isCheckout: isCheckout, note: note)
            }
            idle(until: start.date)
            openDay(start.day, at: start)
            if isCheckout {
                place(.checkout(item), id: "out-\(item.id)", height: metrics.checkout, until: start.date)
                return
            }
            let hours = item.kind == .stay ? 0 : max(item.duration / 3_600, 0)
            let height = max(metrics.height(hours: hours), item.kind == .stay ? metrics.pointItem : metrics.itemMinimum) + (note == nil ? 0 : metrics.note)
            let top = y
            place(.item(item, note: note, lane: 0), id: "item-\(item.id)", height: height, until: item.kind == .stay ? start.date : item.end.date)
            if item.kind != .stay, hours > PlanMetrics.longest { fold(item, top: top) }
            guard item.kind.isTravel else { return }
            if item.clockChange != 0 {
                place(.clockChange(item), id: "clock-\(item.id)",
                      height: metrics.clockChange, until: item.end.date)
            }
            openDay(item.end.day, at: item.end)
        }

        /// Something that begins before the last thing has finished goes beside it, at its own height on the ruler.
        private mutating func overlap(_ item: TripItem, isCheckout: Bool, note: PlanNote?) {
            // Checking in takes no time. The nights that follow are not something else happening.
            let start = isCheckout ? item.end.date : item.start.date, end = isCheckout || item.kind == .stay ? start : item.end.date
            let room = isCheckout ? metrics.checkout : metrics.itemMinimum + (note == nil ? 0 : metrics.note)
            guard let top = clear(room, at: start) else { return }
            let kind: Entry.Kind = isCheckout ? .checkout(item) : .item(item, note: note, lane: item.kind == .stay ? 0 : 1)
            if end > clock { knots.append(Knot(date: end, y: y + metrics.height(hours: end.timeIntervalSince(clock) / 3_600))) }
            let bottom = max(knots.last { $0.date <= end }?.y ?? top, height(of: end), top + room)
            entries.append(Entry(id: "\(isCheckout ? "out" : "item")-\(item.id)", kind: kind, top: top, height: bottom - top))
            clock = max(clock, end)
            y = max(knots.last?.y ?? y, bottom)
            if y > knots.last?.y ?? 0 { knots.append(Knot(date: clock, y: y)) }
        }

        private func height(of date: Date) -> Double {
            guard let index = knots.lastIndex(where: { $0.date <= date }) else { return 0 }
            guard index + 1 < knots.count else { return knots[index].y }
            let a = knots[index], b = knots[index + 1]
            return a.y + (b.y - a.y) * date.timeIntervalSince(a.date) / max(b.date.timeIntervalSince(a.date), 1)
        }

        /// Finds an instant already laid out, and runs the scale longer on either side of it until the words of
        /// something put there would touch no others.
        private mutating func clear(_ room: Double, at date: Date) -> Double? {
            guard let index = knots.lastIndex(where: { $0.date <= date }) else { return nil }
            var top = height(of: date)
            knots.insert(Knot(date: date, y: top), at: index + 1)
            let above = entries.filter { $0.top <= top }.map { $0.top + words(of: $0) }.max() ?? top
            if above > top {
                stretch(by: above - top, below: top, from: index + 1)
                top = above
            }
            let below = entries.filter { $0.top > top && words(of: $0) > 0 }.map(\.top).min() ?? .infinity
            if below < top + room { stretch(by: top + room - below, below: top, from: index + 2) }
            return top
        }

        private mutating func stretch(by gap: Double, below line: Double, from index: Int) {
            for index in knots.indices.dropFirst(index) { knots[index].y += gap }
            for index in breaks.indices where breaks[index].y > line { breaks[index].y += gap }
            for index in entries.indices where entries[index].bottom > line {
                if entries[index].top > line { entries[index].top += gap } else { entries[index].height += gap }
            }
            y += gap
        }

        /// How much of an entry its words may take. A title can run to two lines.
        private func words(of entry: Entry) -> Double {
            switch entry.kind {
            case .item(_, let note, _): metrics.itemMinimum + metrics.idleMinimum + (note == nil ? 0 : metrics.note)
            case .idle: 0
            case .checkout, .clockChange, .day, .free: entry.height
            }
        }

        private mutating func idle(until date: Date) {
            guard !entries.isEmpty, date > clock else { return }
            // Each midnight on the way starts a day, so an empty day still has its place and its name.
            while let today = day {
                let zone = trip.zone(at: clock), midnight = (today + 1).at(0, in: zone)
                guard midnight <= date else { break }
                fold(until: midnight)
                openDay(today + 1, at: Moment(date: midnight, zoneID: zone.identifier))
            }
            fold(until: date)
        }

        /// Runs the middle of a long item at a slower scale, between two marked breaks.
        private mutating func fold(_ item: TripItem, top: Double) {
            let open = PlanMetrics.openEnds * metrics.hour, bottom = y
            guard bottom - top > open * 2, let last = knots.popLast() else { return }
            let ends = [Knot(date: item.start.date.addingTimeInterval(PlanMetrics.openEnds * 3_600), y: top + open),
                        Knot(date: item.end.date.addingTimeInterval(-PlanMetrics.openEnds * 3_600), y: bottom - open)]
            knots += ends + [last]
            breaks += ends.map { Break(y: $0.y, item: item.id) }
        }

        private mutating func free() {
            guard let day else { return }
            place(.free(day), id: "free-\(day.number)", height: metrics.freeDay, until: clock)
        }

        private mutating func fold(until date: Date) {
            guard date > clock else { return }
            if case .day? = entries.last?.kind, let day, isLast || date.timeIntervalSince(clock) > 22 * 3_600 {
                place(.free(day), id: "free-\(day.number)", height: metrics.freeDay, until: date)
                return
            }
            let hours = date.timeIntervalSince(clock) / 3_600
            let height = hours < 0.75 ? hours * metrics.hour : min(max(hours * metrics.idleHour, metrics.idleMinimum), metrics.idleMaximum)
            if hours > PlanMetrics.longest { breaks.append(Break(y: y + height / 2, item: nil)) }
            place(.idle(hours: hours), id: "idle-\(Int(clock.timeIntervalSince1970))", height: height, until: date)
        }

        private mutating func openDay(_ next: Day, at moment: Moment) {
            guard day.map({ next > $0 }) ?? true else { return }
            day = next
            place(.day(next, city: trip.city(at: moment.date)), id: "day-\(next.number)", height: metrics.dayHeader, until: moment.date)
        }

        private mutating func place(_ kind: Entry.Kind, id: String, height: Double, until date: Date) {
            if knots.isEmpty { knots.append(Knot(date: clock, y: y)) }
            entries.append(Entry(id: id, kind: kind, top: y, height: height))
            y += height
            clock = max(clock, date)
            knots.append(Knot(date: clock, y: y))
        }
    }
}
