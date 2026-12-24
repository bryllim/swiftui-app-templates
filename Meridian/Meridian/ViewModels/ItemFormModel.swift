import Foundation
import Observation

/// Anything on a trip, being added or changed.
@MainActor
@Observable
final class ItemFormModel: FormModel {
    enum End: Hashable, Sendable { case from, to }

    /// The trip it belongs to.
    var state = LoadState<Trip>.loading
    let desk: Desk
    let id: TripItem.ID?
    /// The day it was asked for on, if it was.
    private let day: Day?
    private(set) var wording = Wording()

    private(set) var draft: TripItem
    var title = ""
    var choosing: End?

    init(desk: Desk, id: TripItem.ID?, day: Day? = nil) {
        (self.desk, self.id, self.day) = (desk, id, day)
        let moment = Moment(date: desk.time.now, zoneID: desk.time.zone.identifier)
        draft = TripItem(id: id ?? UUID(), kind: .flight, title: "", start: moment, end: moment)
    }

    var isNew: Bool { id == nil }

    func content(from logbook: Logbook) throws -> Trip? {
        let trip = try logbook.open(desk)
        wording = Wording(logbook.settings)
        if let id {
            guard let item = trip.item(id) else { throw RepositoryError.tripMissing }
            (draft, title) = (item, item.title)
        } else {
            begin(in: trip)
        }
        return trip
    }

    /// A first guess: the first free time on the day asked for, or on the first day still ahead, in whichever place the trip is by then.
    private func begin(in trip: Trip) {
        let today = trip.today(at: desk.time.now, phone: desk.time.zone)
        draft.start = trip.opening(on: day ?? max(trip.start?.day ?? today, today))
        draft.from = trip.place(at: draft.start.date)
        draft.end.zoneID = draft.start.zoneID
        // A trip starts with how to get there. After that, things to do are what is added most.
        setKind(trip.items.isEmpty ? .flight : .place)
    }

    // MARK: Filling in

    func setKind(_ kind: TripItem.Kind) {
        let isStart = draft.duration == 0 && isNew
        draft.kind = kind
        draft.needsBooking = kind != .place
        if !draft.needsBooking { draft.isBooked = false }
        if isNew || isStart { draft.headStart = kind == .flight ? 150 : (kind == .stay ? 0 : 30) }
        if !kind.isTravel {
            draft.to = nil
            draft.end = Moment(date: draft.end.date, zoneID: draft.start.zoneID)
        }
        if kind == .stay {
            draft.start = Moment(date: draft.start.day.at(15, in: draft.start.zone), zoneID: draft.start.zoneID)
            draft.end = Moment(date: (draft.start.day + 1).at(11, in: draft.start.zone), zoneID: draft.start.zoneID)
        } else if isNew {
            draft.end.date = draft.start.date.addingTimeInterval(length(of: kind))
        }
    }

    /// How long this usually takes. For a flight, the distance at cruising speed and forty minutes for the two ends.
    private func length(of kind: TripItem.Kind) -> TimeInterval {
        var hours = kind == .place ? 2.0 : 1.5
        if kind.isTravel, let from = Atlas.place(draft.from), let to = Atlas.place(draft.to), from != to {
            let distance = GreatCircle(from: from.point, to: to.point).kilometres
            hours = kind == .flight ? distance / 830 + 0.67 : max(distance / 130, 0.3)
        }
        return (hours * 12).rounded(.up) * 300
    }

    /// The same time on the clock, now that it is a clock somewhere else.
    func choose(_ place: Place) {
        defer { choosing = nil }
        let length = draft.duration, isGuess = isNew
        switch choosing {
        case .from:
            draft.from = place.id
            draft.start = draft.start.in(place.zoneID)
            // Until it goes somewhere, it ends where it began.
            if draft.to == nil { draft.end = draft.end.in(place.zoneID) }
        case .to:
            draft.to = place.id
            draft.end.zoneID = place.zoneID
        case nil: return
        }
        if draft.kind.isTravel { draft.end.date = draft.start.date.addingTimeInterval(isGuess ? self.length(of: draft.kind) : length) }
    }

    /// Moving the start takes the end with it.
    func setStart(_ date: Date) {
        let length = draft.duration
        draft.start.date = date
        draft.end.date = date.addingTimeInterval(length)
    }

    func setEnd(_ date: Date) { draft.end.date = date }
    func setReference(_ text: String) { draft.reference = text }
    func setNote(_ text: String) { draft.note = text }
    func setBooked(_ isBooked: Bool) { draft.isBooked = isBooked }
    func setNeedsBooking(_ isNeeded: Bool) {
        draft.needsBooking = isNeeded
        if !isNeeded { draft.isBooked = false }
    }
    func setHeadStart(_ minutes: Int) { draft.headStart = min(max(minutes, 0), 480) }

    // MARK: Checking

    /// What it is called if nothing is typed. Only journeys and stays name themselves.
    var suggestedTitle: String {
        switch draft.kind {
        case .flight, .train: Atlas.place(draft.to).map { "\(Wording.kind(draft.kind)) to \($0.city)" } ?? ""
        case .stay: Atlas.place(draft.from).map { "Stay in \($0.city)" } ?? ""
        case .place, .reservation: ""
        }
    }

    /// The draft with its title settled.
    var item: TripItem {
        var item = draft
        item.title = title.trimmed.isEmpty ? suggestedTitle : title.trimmed
        (item.reference, item.note) = (draft.reference.trimmed, draft.note.trimmed)
        return item
    }

    /// What is wrong with it, or will be tight, said while it can still be changed.
    var warning: String? {
        guard var trip = state.value else { return nil }
        if draft.duration < 0 { return "It ends before it starts." }
        trip.items.removeAll { $0.id == draft.id }
        trip.items.append(item)
        return Connections.check(trip)[draft.id].map { "\(wording.note($0.problem))." }
    }

    var canSave: Bool {
        guard !item.title.isEmpty, draft.duration >= 0, draft.from != nil else { return false }
        return !draft.kind.isTravel || (draft.to != nil && draft.to != draft.from)
    }

    // MARK: Keeping

    func save() async -> Bool {
        guard canSave, let trip = state.value else { return false }
        let item = item
        return await perform {
            try await desk.repository.update(trip.id) { trip in
                if let index = trip.items.firstIndex(where: { $0.id == item.id }) { trip.items[index] = item } else { trip.items.append(item) }
            }
        }
    }

    func delete() async -> Bool {
        guard let trip = state.value, let index = trip.items.firstIndex(where: { $0.id == id }) else { return false }
        let item = trip.items[index], repository = desk.repository
        return await perform(saying: "\(item.title) deleted", undo: {
            try await repository.update(trip.id) { $0.items.insert(item, at: min(index, $0.items.count)) }
        }, {
            try await repository.update(trip.id) { $0.items.removeAll { $0.id == item.id } }
        })
    }
}

extension Trip {
    /// The place the traveller is in, or last set off from.
    func place(at date: Date) -> Place.ID {
        let travel = ordered.filter(\.kind.isTravel)
        if let last = travel.last(where: { $0.start.date <= date }) { return last.to ?? destination }
        // With no journeys planned yet, the trip itself says where it is.
        return travel.first?.from ?? destination
    }

    /// The first hour and a half with nothing in it, by day, from ten in the morning on. Looks up to three days ahead,
    /// because the day of a long flight has no room at all.
    func opening(on day: Day) -> Moment {
        func moment(_ date: Date) -> Moment { Moment(date: date, zoneID: Atlas.place(place(at: date))?.zoneID ?? zone(at: date).identifier) }
        let first = day.at(10, in: zone(at: day.noon)), timed = items.filter { $0.kind != .stay }
        for step in 0..<144 {
            let from = moment(first.addingTimeInterval(Double(step) * 1_800)), to = from.date.addingTimeInterval(5_400)
            guard (10 * 60...20 * 60).contains(from.minuteOfDay), !timed.contains(where: { $0.start.date < to && $0.end.date > from.date }) else { continue }
            return from
        }
        return moment(first)
    }
}
