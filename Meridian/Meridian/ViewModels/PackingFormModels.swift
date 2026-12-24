import Foundation
import Observation

/// One thing to pack: what, how many, and in which bag.
@MainActor
@Observable
final class ThingFormModel: FormModel {
    var state = LoadState<Trip>.loading
    let desk: Desk
    let id: Bag.Thing.ID?

    var name = ""
    private(set) var count = 1
    var bag: Bag.ID?
    private var isPacked = false

    init(desk: Desk, id: Bag.Thing.ID?, bag: Bag.ID?) { (self.desk, self.id, self.bag) = (desk, id, bag) }

    var isNew: Bool { id == nil }
    var canSave: Bool { !name.trimmed.isEmpty }
    var bags: [Bag] { state.value?.bags ?? [] }

    func content(from logbook: Logbook) throws -> Trip? {
        let trip = try logbook.open(desk)
        if let id {
            guard let home = trip.bags.first(where: { $0.things.contains { $0.id == id } }), let thing = home.things.first(where: { $0.id == id }) else {
                throw RepositoryError.tripMissing
            }
            (name, count, bag, isPacked) = (thing.name, thing.count, home.id, thing.isPacked)
        }
        bag = bag ?? trip.bags.first?.id
        return trip
    }

    func setCount(_ next: Int) { count = min(max(next, 1), 99) }

    func save() async -> Bool {
        guard canSave, let trip = state.value else { return false }
        let thing = Bag.Thing(id: id ?? UUID(), name: name.trimmed, count: count, isPacked: isPacked), bag = bag, spare = Bag(id: UUID(), name: "Bag")
        return await perform {
            try await desk.repository.update(trip.id) { trip in
                if trip.bags.isEmpty { trip.bags.append(spare) }
                let place = trip.bags.firstIndex { $0.id == bag } ?? 0
                // In the same bag it keeps its place in the list. In another it goes to the end.
                if let index = trip.bags[place].things.firstIndex(where: { $0.id == thing.id }) {
                    trip.bags[place].things[index] = thing
                } else {
                    for other in trip.bags.indices { trip.bags[other].things.removeAll { $0.id == thing.id } }
                    trip.bags[place].things.append(thing)
                }
            }
        }
    }
}

/// A bag's name.
@MainActor
@Observable
final class BagFormModel: FormModel {
    var state = LoadState<Trip>.loading
    let desk: Desk
    let id: Bag.ID?
    var name = ""

    init(desk: Desk, id: Bag.ID?) { (self.desk, self.id) = (desk, id) }

    var isNew: Bool { id == nil }
    var canSave: Bool { !name.trimmed.isEmpty }
    /// How many things would go with it.
    var count: Int { state.value?.bags.first { $0.id == id }?.things.count ?? 0 }

    func content(from logbook: Logbook) throws -> Trip? {
        let trip = try logbook.open(desk)
        if let id {
            guard let bag = trip.bags.first(where: { $0.id == id }) else { throw RepositoryError.tripMissing }
            name = bag.name
        }
        return trip
    }

    func save() async -> Bool {
        guard canSave, let trip = state.value else { return false }
        let name = name.trimmed, id = id, new = UUID()
        return await perform {
            try await desk.repository.update(trip.id) { trip in
                if let index = trip.bags.firstIndex(where: { $0.id == id }) { trip.bags[index].name = name } else { trip.bags.append(Bag(id: new, name: name)) }
            }
        }
    }

    func delete() async -> Bool {
        guard let trip = state.value, let place = trip.bags.firstIndex(where: { $0.id == id }) else { return false }
        let bag = trip.bags[place], repository = desk.repository
        return await perform(saying: "\(bag.name) removed", undo: {
            try await repository.update(trip.id) { $0.bags.insert(bag, at: min(place, $0.bags.count)) }
        }, {
            try await repository.update(trip.id) { $0.bags.removeAll { $0.id == bag.id } }
        })
    }
}
