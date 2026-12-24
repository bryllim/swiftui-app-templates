import Foundation

/// How ready a trip is, as three counts. Each has a ring on the instrument, and the ring's tilt is what is left to do.
struct Readiness: Hashable, Sendable {
    struct Part: Hashable, Sendable {
        var done: Int
        var total: Int

        /// Nothing to do counts as done.
        var share: Double { total == 0 ? 1 : Double(done) / Double(total) }
        var left: Int { total - done }
        var isDone: Bool { done >= total }
    }

    var booked: Part
    var papers: Part
    var packed: Part

    init(booked: Part, papers: Part, packed: Part) {
        (self.booked, self.papers, self.packed) = (booked, papers, packed)
    }

    init(_ trip: Trip) {
        let bookings = trip.items.filter(\.needsBooking), things = trip.bags.flatMap(\.things)
        booked = Part(done: bookings.count(where: \.isBooked), total: bookings.count)
        papers = Part(done: trip.papers.count(where: \.isReady), total: trip.papers.count)
        packed = Part(done: things.count(where: \.isPacked), total: things.count)
    }

    /// Everything done, of which there has to have been something.
    var isReady: Bool { booked.total + packed.total > 0 && booked.isDone && papers.isDone && packed.isDone }
}

/// Where a trip stands at one instant.
enum TripPhase: Hashable, Sendable {
    /// Nothing in it yet.
    case unplanned
    case ahead(days: Int)
    case underWay(day: Int, of: Int)
    case over(daysAgo: Int)

    init(_ trip: Trip, at now: Date, phone: TimeZone) {
        guard let start = trip.start, let end = trip.end else { self = .unplanned; return }
        let today = trip.today(at: now, phone: phone)
        if now < start.date, start.day > today {
            self = .ahead(days: start.day - today)
        } else if now < end.date {
            self = .underWay(day: max(today - start.day + 1, 1), of: end.day - start.day + 1)
        } else {
            self = .over(daysAgo: max(today - end.day, 0))
        }
    }
}
