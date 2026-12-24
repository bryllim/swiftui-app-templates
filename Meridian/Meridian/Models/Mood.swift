import Foundation

/// The instrument's moods. It is the app's character, and it has no face: everything is in how the rings
/// stand to each other, how they move, and how much light is on them.
enum Mood: String, CaseIterable, Codable, Sendable {
    /// Rings at rest at different angles. Nothing to say yet.
    case idle
    /// Rings part way in, as far as the trip is ready, turning towards the finger.
    case planning
    /// Every ring in one plane, edges catching the light. Ready to go.
    case aligned
    /// In one plane and turning slowly. The trip is under way.
    case travelling
    /// Closed flat and facing you, lamps low. The trip is over.
    case home
    /// Rings off their axis, no light. Something went wrong.
    case lost

    var spoken: String {
        switch self {
        case .idle, .planning: "The instrument, at rest"
        case .aligned: "The instrument, every ring in line"
        case .travelling: "The instrument, turning"
        case .home: "The instrument, closed"
        case .lost: "The instrument, dark and out of line"
        }
    }
}

/// What the instrument is showing.
struct GyroState: Hashable, Sendable {
    struct Leg: Hashable, Sendable {
        var from: GeoPoint
        var to: GeoPoint
        var isNext: Bool
    }

    var mood: Mood
    /// How far each of the three inner rings has come into line, 0 to 1: booked, papers, packed.
    var booked = 0.0
    var papers = 0.0
    var packed = 0.0
    var legs: [Leg] = []
    /// Where the sun is overhead.
    var sun = GeoPoint(latitude: 0, longitude: 0)
    /// The time of what is next, as a share of the day, where the yellow index sits on the outer ring.
    var nextTime: Double?
    /// Set on a flight's own page: the globe is most of the picture, turned to this place on the way, and a light marks it.
    var here: GeoPoint?
    /// True until the trip has been read: the instrument stands in the dark, and the lamps come up with the news.
    var isWaiting = false

    /// Turns slowly by itself for a while.
    var cruises: Bool { mood == .travelling && here == nil }

    init(mood: Mood) { self.mood = mood }

    static var waiting: GyroState {
        var state = GyroState(mood: .idle)
        state.isWaiting = true
        return state
    }

    init(mood: Mood, trip: Trip, now: Date) {
        self.mood = mood
        let readiness = Readiness(trip)
        (booked, papers, packed) = (readiness.booked.share, readiness.papers.share, readiness.packed.share)
        let next = trip.nextTravel(after: now)
        // Trains are too short to see on a globe this size.
        let flights = trip.ordered.filter { $0.kind == .flight }
        let nextFlight = flights.first { $0.end.date > now }
        legs = flights.compactMap { item in
            guard let from = Atlas.place(item.from), let to = Atlas.place(item.to) else { return nil }
            return Leg(from: from.point, to: to.point, isNext: item.id == nextFlight?.id)
        }
        sun = Sunlight(at: now).overhead
        if let start = next?.start {
            let seconds = start.date.timeIntervalSince1970 + Double(start.offset)
            nextTime = (seconds / 86_400).truncatingRemainder(dividingBy: 1)
        }
    }
}
