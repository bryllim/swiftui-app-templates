import Foundation
import Observation

/// A trip's name, places and dates.
@MainActor
@Observable
final class TripFormModel: FormModel {
    enum End: Hashable, Sendable { case home, destination }

    /// The trip as it was, for a trip that exists.
    var state = LoadState<Trip?>.loading
    let desk: Desk
    let id: Trip.ID?

    var name = ""
    var home: Place.ID?
    var destination: Place.ID?
    private(set) var leaves: Day
    private(set) var returns: Day
    /// Whether everything planned goes with the first day when that is moved.
    var movesPlan = true
    /// Set while a place is being looked up.
    var choosing: End?

    init(desk: Desk, id: Trip.ID?) {
        (self.desk, self.id) = (desk, id)
        leaves = desk.time.today + 30
        returns = desk.time.today + 37
    }

    var isNew: Bool { id == nil }
    var canSave: Bool { home != nil && destination != nil && !shownName.isEmpty }
    /// What it is called if nothing is typed.
    var suggestedName: String { Atlas.place(destination)?.city ?? "" }
    private var shownName: String { name.trimmed.isEmpty ? suggestedName : name.trimmed }
    /// How far the first day has been moved from where it was.
    var shift: Int { (state.value ?? nil)?.start.map { leaves - $0.day } ?? 0 }
    var canMovePlan: Bool { shift != 0 && (state.value ?? nil)?.items.isEmpty == false }

    func content(from logbook: Logbook) throws -> Trip?? {
        guard let id else {
            // Most trips start from the same place as the last one did.
            (leaves, returns) = (desk.today(in: logbook) + 30, desk.today(in: logbook) + 37)
            if home == nil { home = logbook.trips.last?.home ?? Self.nearest(to: desk.time.zone) }
            return .some(nil)
        }
        guard let trip = logbook.trip(id) else { throw RepositoryError.tripMissing }
        (name, home, destination) = (trip.name, trip.home, trip.destination)
        if let start = trip.start?.day, let end = trip.end?.day { (leaves, returns) = (start, end) }
        return .some(trip)
    }

    /// The biggest place on the phone's own clock, as a first guess at home.
    private static func nearest(to zone: TimeZone) -> Place.ID? {
        Atlas.places.first { !$0.isAirport && $0.zoneID == zone.identifier }?.id
    }

    /// Keeps the length when the first day moves, and never lets the last come before it.
    func setLeaves(_ day: Day) {
        returns = returns + (day - leaves)
        leaves = day
    }

    func setReturns(_ day: Day) { returns = max(day, leaves) }

    func choose(_ place: Place) {
        switch choosing {
        case .home: home = place.id
        case .destination: destination = place.id
        case nil: break
        }
        choosing = nil
    }

    func save() async -> Bool {
        guard canSave, let home, let destination, let old = state.value else { return false }
        let name = shownName, leaves = leaves, returns = returns, shift = movesPlan ? shift : 0
        guard let old else {
            var trip = Trip(id: UUID(), name: name, home: home, destination: destination, leaves: leaves, returns: returns)
            if Atlas.place(home)?.country != Atlas.place(destination)?.country { trip.papers.append(Paper(id: UUID(), title: "Passport")) }
            trip.papers.append(Paper(id: UUID(), title: "Travel insurance"))
            let isKept = await perform { [trip] in try await desk.repository.add(trip) }
            if isKept { desk.chosen = trip.id }
            return isKept
        }
        return await perform {
            try await desk.repository.update(old.id) { trip in
                (trip.name, trip.home, trip.destination) = (name, home, destination)
                if shift != 0 { trip.items = trip.items.map { $0.moved(byDays: shift) } }
                (trip.leaves, trip.returns) = (leaves, returns)
            }
        }
    }
}

extension TripItem {
    /// The same times on the clock, some days on. Not the same number of hours on, if daylight saving changes between.
    func moved(byDays days: Int) -> TripItem {
        var copy = self
        copy.start = start.moved(byDays: days)
        copy.end = end.moved(byDays: days)
        return copy
    }
}

extension Moment {
    /// Minutes past midnight on its own clock.
    var minuteOfDay: Int { (Int(date.timeIntervalSince1970.rounded(.down)) + offset - day.number * 86_400) / 60 }

    func moved(byDays days: Int) -> Moment { on(day + days) }

    /// The same time on another day.
    func on(_ day: Day) -> Moment { Moment(date: day.at(minuteOfDay / 60, minuteOfDay % 60, in: zone), zoneID: zoneID) }

    /// The same time on the clock of another place.
    func `in`(_ zoneID: String) -> Moment {
        let zone = TimeZone(identifier: zoneID) ?? .gmt
        return Moment(date: day.at(minuteOfDay / 60, minuteOfDay % 60, in: zone), zoneID: zoneID)
    }
}
