import Foundation
import Observation

/// Daylight along a stretch of time, for the ruler on an item's page.
struct LightStrip: Hashable, Sendable {
    var start: Date
    var end: Date
    /// Daylight from 0 to 1, at even steps.
    var light: [Double]
    /// The part of it the item takes up.
    var span: ClosedRange<Double>
    /// Hours by the first clock, and by the second if there is one. Each as a share of the strip.
    var hours: [Hour]
    var farHours: [Hour]

    struct Hour: Hashable, Sendable { var share: Double, hour: Int }

    /// A journey from end to end, or the whole of the day something happens on.
    init(_ item: TripItem) {
        if item.kind.isTravel {
            (start, end) = (item.start.date, item.end.date)
        } else {
            let zone = item.start.zone
            (start, end) = (item.start.day.at(0, in: zone), (item.start.day + 1).at(0, in: zone))
        }
        let length = max(end.timeIntervalSince(start), 1), start = start
        let from = Atlas.place(item.from)?.point ?? GeoPoint(latitude: 0, longitude: 0), way = GreatCircle(from: from, to: Atlas.place(item.to)?.point ?? from)
        light = (0...120).map { step in
            let share = Double(step) / 120
            return Sunlight(at: start.addingTimeInterval(length * share)).daylight(at: item.kind.isTravel ? way.point(at: share) : from)
        }
        let first = item.start.date.timeIntervalSince(start) / length, last = item.end.date.timeIntervalSince(start) / length
        span = min(max(first, 0), 1)...min(max(last, first, 0), 1)
        hours = Self.hours(item.start.zone, start, length)
        farHours = item.clockChange == 0 ? [] : Self.hours(item.end.zone, start, length)
    }

    private static func hours(_ zone: TimeZone, _ start: Date, _ length: TimeInterval) -> [Hour] {
        let offset = Double(zone.secondsFromGMT(for: start)), first = ((start.timeIntervalSince1970 + offset) / 3_600).rounded(.up)
        return stride(from: first, through: (start.timeIntervalSince1970 + length + offset) / 3_600, by: 1).map { hour in
            Hour(share: (hour * 3_600 - offset - start.timeIntervalSince1970) / length, hour: ((Int(hour) % 24) + 24) % 24)
        }
    }

    func date(at share: Double) -> Date { start.addingTimeInterval(end.timeIntervalSince(start) * share) }
}

/// One line of what is known about an item.
struct Fact: Hashable, Sendable, Identifiable {
    var title: String
    var value: String
    var id: String { title }
}

struct ItemContent: Hashable, Sendable {
    var item: TripItem
    var isNext: Bool
    var wording: Wording
    /// The instrument with this journey on its globe. Only flights are long enough to see.
    var gyro: GyroState?
    /// Nothing for a stay, which runs over days.
    var strip: LightStrip?
    /// How the light falls, in a sentence.
    var light: String?
    var clocks: String?
    var problem: String?
    var facts: [Fact]

    init(item: TripItem, trip: Trip, now: Date, wording: Wording) {
        (self.item, self.wording) = (item, wording)
        isNext = trip.ordered.first { $0.start.date > now }?.id == item.id
        strip = item.kind == .stay ? nil : LightStrip(item)
        light = Self.light(item, wording)
        clocks = item.kind.isTravel && item.clockChange != 0 ? wording.clockChange(item) : nil
        problem = Connections.check(trip)[item.id].map { "\(wording.note($0.problem))." }
        facts = Self.facts(item, wording)
        guard item.kind == .flight, let from = Atlas.place(item.from), let to = Atlas.place(item.to) else { return }
        var state = GyroState(mood: .travelling)
        state.legs = [GyroState.Leg(from: from.point, to: to.point, isNext: true)]
        state.sun = Sunlight(at: item.start.date).overhead
        gyro = state
        gyro = gyro(at: 0)
    }

    private static func light(_ item: TripItem, _ wording: Wording) -> String? {
        guard item.kind != .stay else { return nil }
        guard item.kind.isTravel else {
            let place = Atlas.place(item.from)?.point ?? GeoPoint(latitude: 0, longitude: 0), zone = item.start.zone, day = item.start.day
            let changes = Daylight.changes(from: day.at(0, in: zone), to: (day + 1).at(0, in: zone)) { _ in place }
            let parts = changes.map { "\($0.isRise ? "sunrise" : "sunset") \(wording.time($0.date, in: zone).spoken)" }
            let sentence = parts.isEmpty ? "The sun does not rise or set that day." : "\(parts.joined(separator: ", "))."
            return sentence.prefix(1).uppercased() + sentence.dropFirst()
        }
        let dark = Daylight.darkness(from: item.start.date, to: item.end.date, along: item)
        if dark < 300 { return "In daylight all the way." }
        if dark > item.duration - 300 { return "In the dark all the way." }
        return "In the dark for \(Wording.duration(dark)) of the \(Wording.duration(item.duration))."
    }

    private static func facts(_ item: TripItem, _ wording: Wording) -> [Fact] {
        var facts: [Fact] = []
        if item.kind.isTravel, let from = Atlas.place(item.from), let to = Atlas.place(item.to) {
            facts.append(Fact(title: "Distance", value: wording.distance(GreatCircle(from: from.point, to: to.point).kilometres)))
        } else if let place = Atlas.place(item.from) {
            facts.append(Fact(title: "Where", value: place.city == place.country ? place.city : "\(place.city), \(place.country)"))
        }
        if item.headStart > 0 {
            let leave = item.start.date.addingTimeInterval(-Double(item.headStart) * 60)
            facts.append(Fact(title: "Time to leave", value: wording.time(leave, in: item.start.zone).spoken))
        }
        if !item.reference.isEmpty { facts.append(Fact(title: "Reference", value: item.reference)) }
        if !item.note.isEmpty { facts.append(Fact(title: "Notes", value: item.note)) }
        return facts
    }

    /// The instrument part way along: the globe turns to where the plane is, with the sun where it is by then.
    func gyro(at share: Double) -> GyroState? {
        guard var state = gyro, let strip, let leg = state.legs.first else { return nil }
        state.here = GreatCircle(from: leg.from, to: leg.to).point(at: share)
        let date = strip.date(at: share)
        state.sun = Sunlight(at: date).overhead
        // The index on the outer ring keeps the time of the place left behind.
        state.nextTime = Double(Moment(date: date, zoneID: item.start.zoneID).minuteOfDay) / 1_440
        return state
    }

    /// Both clocks at a point on the way.
    func reading(at share: Double) -> (from: ClockText, to: ClockText, isDark: Bool)? {
        guard let strip else { return nil }
        let date = strip.date(at: share)
        return (wording.time(date, in: item.start.zone), wording.time(date, in: item.end.zone), strip.light[Int((share * 120).rounded())] < 0.5)
    }
}

/// One thing on the trip.
@MainActor
@Observable
final class ItemViewModel: EditingModel {
    var state = LoadState<ItemContent>.loading
    let desk: Desk
    let id: TripItem.ID
    private var tripID: Trip.ID?

    init(desk: Desk, id: TripItem.ID) { (self.desk, self.id) = (desk, id) }

    func content(from logbook: Logbook) throws -> ItemContent? {
        let trip = try logbook.open(desk)
        guard let item = trip.item(id) else { throw RepositoryError.tripMissing }
        tripID = trip.id
        return ItemContent(item: item, trip: trip, now: desk.time.now, wording: Wording(logbook.settings))
    }

    func setBooked(_ isBooked: Bool) async {
        guard let tripID, let id = state.value?.item.id else { return }
        await perform {
            try await desk.repository.update(tripID) { trip in
                guard let index = trip.items.firstIndex(where: { $0.id == id }) else { return }
                trip.items[index].isBooked = isBooked
            }
        }
    }
}
