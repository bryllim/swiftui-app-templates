import Foundation
import Observation

/// A day of the trip, on the ruler above the plan.
struct PlanDay: Hashable, Sendable, Identifiable {
    var day: Day
    /// `Tue`
    var weekday: String
    var number: String
    /// `Tuesday, 6 January`
    var spoken: String
    var id: Day { day }
}

/// How the reader's text size changes the page.
struct PlanText: Hashable, Sendable {
    /// How much larger than usual the text is.
    var scale = 1.0
    var isStacked = false
}

struct PlanContent: Hashable, Sendable {
    var tripID: Trip.ID
    var title: String
    var dates: String
    var days: [PlanDay]
    /// What comes next. The one yellow thing on the page.
    var nextID: TripItem.ID?
    var now: Date
    /// Whether the line for now belongs on the page.
    var isUnderWay: Bool
    var here: TimeZone
    var layout: PlanLayout
    var wording: Wording

    init(trip: Trip, now: Date, phone: TimeZone = .autoupdatingCurrent, text: PlanText = PlanText(), wording: Wording = Wording()) {
        (tripID, title, self.now, self.wording) = (trip.id, trip.name, now, wording)
        layout = PlanLayout(trip, metrics: PlanMetrics(scale: text.scale, isStacked: text.isStacked))
        nextID = trip.ordered.first { $0.start.date > now }?.id
        isUnderWay = trip.isUnderWay(at: now)
        here = trip.zone(at: now)
        dates = if let first = trip.start?.day, let last = trip.end?.day { Wording.span(first, last, today: trip.today(at: now, phone: phone)) } else { "" }
        // A day the date line swallows has nothing to jump to.
        days = layout.entries.compactMap { entry in
            guard case .day(let day, _) = entry.kind else { return nil }
            return PlanDay(day: day, weekday: Wording.shortWeekday(day), number: "\(day.civil.day)", spoken: Wording.longDate(day))
        }
    }

    /// The day the page shows at a height.
    func day(at y: Double) -> Day? {
        var found: Day?
        for entry in layout.entries {
            guard case .day(let day, _) = entry.kind else { continue }
            if found == nil || entry.top <= y { found = day }
        }
        return found
    }

    func top(of day: Day) -> Double? { layout.entries.first { $0.id == "day-\(day.number)" }?.top }

    /// How many minutes later an item is once it has been carried this far down the page.
    ///
    /// It lands on the hour the ruler shows at its top edge: to five minutes where the hours are to scale, and
    /// to a quarter, half or whole hour where they are folded, whichever is the finest a finger can find there.
    /// On the name of a day it goes to that day, at the time it had.
    func minutes(moving item: TripItem, by distance: Double) -> Int {
        guard abs(distance) >= 1, let row = layout.entries.first(where: { $0.id == "item-\(item.id)" }) else { return 0 }
        // A check-in takes up room and no time, so going down starts from its foot.
        let there = max((distance > 0 ? layout.y(at: item.start.date) ?? row.top : row.top) + distance, 0)
        let zone = item.start.zone, start = item.start.date
        if let day = heading(at: there) {
            return Int((item.start.on(day).date.timeIntervalSince(start) / 60).rounded())
        }
        guard let date = layout.date(at: there), let after = layout.date(at: there + 1) else { return 0 }
        let pace = after.timeIntervalSince(date) / 60
        let step = [5.0, 15, 30].first { $0 >= pace * Self.finest } ?? 60
        // Counted from midnight there, because some clocks are half an hour off the rest.
        let offset = Double(zone.secondsFromGMT(for: date)) / 60
        let target = ((date.timeIntervalSince1970 / 60 + offset) / step).rounded() * step - offset
        return Int((target - start.timeIntervalSince1970 / 60).rounded())
    }

    /// How many points a finger can be trusted to.
    private static let finest = 2.0

    private func heading(at y: Double) -> Day? {
        for entry in layout.entries where entry.top <= y && y < entry.bottom {
            if case .day(let day, _) = entry.kind { return day }
        }
        return nil
    }
}

/// The whole trip, hour by hour.
@MainActor
@Observable
final class PlanViewModel: EditingModel {
    var state = LoadState<PlanContent>.loading
    let desk: Desk
    private var text = PlanText()

    init(desk: Desk) { self.desk = desk }

    func content(from logbook: Logbook) -> PlanContent? {
        guard let trip = desk.trip(in: logbook), trip.start != nil else { return nil }
        return PlanContent(trip: trip, now: desk.time.now, phone: desk.time.zone, text: text, wording: Wording(logbook.settings))
    }

    func fit(_ next: PlanText) async {
        guard next != text else { return }
        text = next
        if state.value != nil { await load() }
    }

    /// Moves something earlier or later, with its length kept.
    func move(_ item: TripItem, byMinutes minutes: Int) async {
        guard minutes != 0, let content = state.value else { return }
        let trip = content.tripID, moved = item.moved(byMinutes: minutes), repository = desk.repository
        func put(_ item: TripItem) async throws {
            try await repository.update(trip) { trip in
                guard let index = trip.items.firstIndex(where: { $0.id == item.id }) else { return }
                (trip.items[index].start, trip.items[index].end) = (item.start, item.end)
            }
        }
        let day = moved.start.day == item.start.day ? "" : "\(Wording.longDate(moved.start.day)), "
        await perform(saying: "\(item.title) moved to \(day)\(content.wording.time(moved.start).spoken)", undo: { try await put(item) }) { try await put(moved) }
    }
}
