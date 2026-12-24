import Foundation

/// Something about the plan that cannot work, or only just.
struct PlanNote: Hashable, Sendable, Identifiable {
    enum Problem: Hashable, Sendable {
        /// Two things at once, for this many minutes.
        case overlap(with: String, minutes: Int)
        /// Too little time to change, in minutes, and how long to allow.
        case shortChange(minutes: Int, needed: Int)
        /// The next journey leaves from somewhere else, and nothing gets you there.
        case gap(from: String, to: String, kilometres: Int)
        /// It ends before it begins.
        case backwards
    }

    /// The later of the two items, where the note is shown.
    var item: TripItem.ID
    var problem: Problem
    var id: TripItem.ID { item }
}

enum Connections {
    /// Minutes to allow between arriving on one journey and leaving on the next.
    static func needed(from arrival: TripItem, to departure: TripItem) -> Int {
        switch (arrival.kind, departure.kind) {
        case (.flight, .flight): 90
        // Bags are dropped an hour before a flight, whatever brought you there.
        case (.train, .flight): 75
        case (.flight, .train): 45
        default: 10
        }
    }

    /// One note at most for each item, the most serious first.
    static func check(_ trip: Trip) -> [TripItem.ID: PlanNote] {
        var notes: [TripItem.ID: PlanNote] = [:]
        func add(_ item: TripItem, _ problem: PlanNote.Problem) {
            if notes[item.id] == nil { notes[item.id] = PlanNote(item: item.id, problem: problem) }
        }
        let items = trip.ordered
        for item in items where item.duration < 0 { add(item, .backwards) }
        // A stay is meant to have other things inside it, so only what happens by the hour can clash.
        let timed = items.filter { $0.kind != .stay && $0.duration >= 0 }
        for (index, later) in timed.enumerated() {
            guard let earlier = timed[..<index].max(by: { $0.end.date < $1.end.date }) else { continue }
            let between = Int((later.start.date.timeIntervalSince(earlier.end.date) / 60).rounded(.down))
            if between < 0 { add(later, .overlap(with: earlier.title, minutes: -between)) }
        }
        let travel = timed.filter(\.kind.isTravel)
        for (arrival, departure) in zip(travel, travel.dropFirst()) {
            guard let there = Atlas.place(arrival.to), let here = Atlas.place(departure.from) else { continue }
            let between = Int((departure.start.date.timeIntervalSince(arrival.end.date) / 60).rounded(.down))
            let distance = GreatCircle(from: there.point, to: here.point).kilometres
            if distance > 120 {
                add(departure, .gap(from: there.city, to: here.city, kilometres: Int(distance.rounded())))
            } else if between >= 0, between < needed(from: arrival, to: departure) {
                add(departure, .shortChange(minutes: between, needed: needed(from: arrival, to: departure)))
            }
        }
        return notes
    }
}
