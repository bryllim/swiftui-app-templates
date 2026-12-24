import Foundation
import Observation

/// One trip on the line that runs through all of them.
struct TripStop: Hashable, Sendable, Identifiable {
    var id: Trip.ID
    var name: String
    var dates: String
    /// `In 12 days`, `Day 5 of 8`, `96 days ago`.
    var standing: String
    var gyro: GyroState
    /// Days between the end of the one before, or today, and the start of this one.
    var gap: Int
    /// The next to begin, or the one under way.
    var isNext: Bool
    var isOpen: Bool
}

struct TripsContent: Hashable, Sendable {
    var past: [TripStop]
    var ahead: [TripStop]
    /// Trips without dates have no place on the line.
    var undated: [TripStop]
    var today: String

    init(logbook: Logbook, open: Trip.ID?, now: Date, zone: TimeZone) {
        let today = logbook.today(at: now, phone: zone)
        self.today = Wording.date(today)
        let dated = logbook.trips.filter { $0.start != nil }.sorted { ($0.start?.date ?? now, $0.name) < ($1.start?.date ?? now, $1.name) }
        let next = dated.first { ($0.end?.date ?? .distantPast) > now }?.id
        var last: Day?
        var stops: [(isOver: Bool, stop: TripStop)] = []
        for trip in dated {
            guard let start = trip.start, let end = trip.end else { continue }
            let isOver = end.date <= now
            // Today is a mark on the line too, so the first trip after it is measured from there.
            let since = isOver ? last : max(last ?? today, today)
            let stop = Self.stop(trip, now: now, zone: zone, dates: Wording.span(start.day, end.day, today: today),
                                 gap: since.map { max(start.day - $0, 0) } ?? 0, isNext: trip.id == next, isOpen: trip.id == open)
            stops.append((isOver, stop))
            last = max(end.day, last ?? end.day)
        }
        past = stops.filter(\.isOver).map(\.stop)
        ahead = stops.filter { !$0.isOver }.map(\.stop)
        undated = logbook.trips.filter { $0.start == nil }.map { Self.stop($0, now: now, zone: zone, dates: "No dates yet", gap: 0, isNext: false, isOpen: $0.id == open) }
    }

    private static func stop(_ trip: Trip, now: Date, zone: TimeZone, dates: String, gap: Int, isNext: Bool, isOpen: Bool) -> TripStop {
        let phase = TripPhase(trip, at: now, phone: zone)
        let mood: Mood = switch phase {
        case .unplanned: .idle
        case .ahead: Readiness(trip).isReady ? .aligned : .planning
        case .underWay: .travelling
        case .over: .home
        }
        return TripStop(id: trip.id, name: trip.name, dates: dates, standing: Wording.phase(phase), gyro: GyroState(mood: mood, trip: trip, now: now),
                        gap: gap, isNext: isNext, isOpen: isOpen)
    }
}

/// Every trip, past and to come, on one line.
@MainActor
@Observable
final class TripsViewModel: EditingModel {
    var state = LoadState<TripsContent>.loading
    let desk: Desk

    init(desk: Desk) { self.desk = desk }

    func content(from logbook: Logbook) -> TripsContent? {
        logbook.trips.isEmpty ? nil : TripsContent(logbook: logbook, open: desk.trip(in: logbook)?.id, now: desk.time.now, zone: desk.time.zone)
    }

    func delete(_ id: Trip.ID) async {
        let repository = desk.repository, chosen = desk.chosen
        guard let trip = try? await repository.logbook().trip(id) else { return }
        await perform(saying: "\(trip.name) deleted", undo: { [desk] in
            try await repository.add(trip)
            desk.chosen = chosen
        }, {
            try await repository.delete(id)
            if desk.chosen == id { desk.chosen = nil }
        })
    }
}
