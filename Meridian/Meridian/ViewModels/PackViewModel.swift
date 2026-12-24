import Foundation
import Observation

struct PackContent: Hashable, Sendable {
    var tripID: Trip.ID
    var title: String
    var bags: [Bag]
    var packed: Readiness.Part
    /// The instrument, whose innermost ring turns as things are packed.
    var gyro: GyroState
    var suggestions: [Packing.Suggestion]
    /// What the suggestions were worked out from.
    var reason: String

    init(trip: Trip, now: Date, zone: TimeZone) {
        let readiness = Readiness(trip)
        (tripID, title, bags, packed) = (trip.id, trip.name, trip.bags, readiness.packed)
        let mood: Mood = switch TripPhase(trip, at: now, phone: zone) {
        case .unplanned: .idle
        case .ahead: readiness.isReady ? .aligned : .planning
        case .underWay: .travelling
        case .over: .home
        }
        gyro = GyroState(mood: mood, trip: trip, now: now)
        // Once a trip is over there is nothing left to suggest.
        suggestions = mood == .home ? [] : Packing.suggestions(for: trip)
        reason = Self.reason(trip)
    }

    private static func reason(_ trip: Trip) -> String {
        let length = "For \(Wording.plural(trip.length, "day"))"
        guard let climate = Packing.climate(of: trip), let start = trip.start else { return "\(length)." }
        let warmth = switch climate {
        case .cold: "cold"
        case .cool: "cool"
        case .warm: "warm"
        case .hot: "hot"
        }
        return "\(length) somewhere usually \(warmth) in \(Wording.month(start.day)). Judged by latitude, not a forecast."
    }
}

/// What goes in which bag.
@MainActor
@Observable
final class PackViewModel: EditingModel {
    var state = LoadState<PackContent>.loading
    let desk: Desk

    init(desk: Desk) { self.desk = desk }

    func content(from logbook: Logbook) -> PackContent? {
        desk.trip(in: logbook).map { PackContent(trip: $0, now: desk.time.now, zone: desk.time.zone) }
    }

    /// Packs a thing, or takes it out again.
    func toggle(_ thing: Bag.Thing.ID) async {
        await edit { $0.change(thing) { $0.isPacked.toggle() } }
    }

    /// Puts a suggestion in the first bag, or in a new one if there is none.
    func take(_ suggestions: [Packing.Suggestion]) async {
        let things = suggestions.map { Bag.Thing(id: UUID(), name: $0.name, count: $0.count) }, bag = UUID()
        await edit { trip in
            if trip.bags.isEmpty { trip.bags.append(Bag(id: bag, name: "Bag")) }
            // The biggest bag is where clothes go. The first is usually the one kept in reach.
            let index = trip.bags.indices.max { trip.bags[$0].things.count < trip.bags[$1].things.count } ?? 0
            trip.bags[index].things += things
        }
    }

    func remove(_ thing: Bag.Thing) async {
        guard let content = state.value, let bag = content.bags.first(where: { $0.things.contains { $0.id == thing.id } }),
              let index = bag.things.firstIndex(where: { $0.id == thing.id }) else { return }
        let id = content.tripID, repository = desk.repository
        await perform(saying: "\(thing.name) removed", undo: {
            try await repository.update(id) { trip in
                guard let place = trip.bags.firstIndex(where: { $0.id == bag.id }) else { return }
                trip.bags[place].things.insert(thing, at: min(index, trip.bags[place].things.count))
            }
        }, {
            try await repository.update(id) { trip in for place in trip.bags.indices { trip.bags[place].things.removeAll { $0.id == thing.id } } }
        })
    }

    private func edit(_ change: @escaping @Sendable (inout Trip) -> Void) async {
        guard let content = state.value else { return }
        await perform { try await desk.repository.update(content.tripID, change) }
    }
}

extension Trip {
    /// Changes one thing, whichever bag it is in.
    mutating func change(_ id: Bag.Thing.ID, _ change: (inout Bag.Thing) -> Void) {
        for bag in bags.indices {
            for index in bags[bag].things.indices where bags[bag].things[index].id == id { change(&bags[bag].things[index]) }
        }
    }
}
