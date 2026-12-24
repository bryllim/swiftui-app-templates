import Foundation
@testable import Meridian

/// Friday 25 December 2026, 9:41 am in London. The sample trip to Japan starts twelve days on.
enum Stage {
    static let london = TimeZone(identifier: "Europe/London")!, tokyo = TimeZone(identifier: "Asia/Tokyo")!
    static let today = Day(2026, 12, 25)
    static let time = FixedTime(now: today.at(9, 41, in: london), zone: london)
    /// The morning of the train to Kyoto.
    static let during = FixedTime(now: (today + 16).at(9, 41, in: tokyo), zone: tokyo)
    static let samples = SampleTrips.make(today: today)
    static let japan = samples.trip(SampleTrips.japanID)!

    /// A moment on 6 January 2027, or some days later, by the clock of a place.
    static func moment(_ hour: Int, _ minute: Int = 0, _ place: Place.ID = "london", day: Int = 0) -> Moment {
        let zone = Atlas.place(place)!.zone
        return Moment(date: (Day(2027, 1, 6) + day).at(hour, minute, in: zone), zoneID: zone.identifier)
    }

    static func item(_ kind: TripItem.Kind = .place, _ title: String = "Something", from start: Moment, to end: Moment, _ place: Place.ID? = "london", _ far: Place.ID? = nil) -> TripItem {
        TripItem(id: UUID(), kind: kind, title: title, start: start, end: end, from: place, to: far)
    }

    static func trip(_ items: [TripItem], leaves: Day? = nil, returns: Day? = nil) -> Trip {
        Trip(id: UUID(), name: "Test", home: "london", destination: "tokyo", leaves: leaves, returns: returns, items: items)
    }

    static func temporaryFile() -> URL { URL.temporaryDirectory.appending(path: "meridian-tests/\(UUID().uuidString)/logbook.json") }

    @MainActor
    static func desk(_ logbook: Logbook = samples, _ behaviour: MockTripRepository.Behaviour = .normal, time: any TimeSource = time) -> Desk {
        Desk(repository: MockTripRepository(logbook, behaviour: behaviour), time: time)
    }
}

extension LoadState {
    var isEmpty: Bool { if case .empty = self { true } else { false } }
    var failure: LoadFailure? { if case .failed(let failure) = self { failure } else { nil } }
}

/// Polls instead of sleeping a fixed time, so it is quick when things work.
@MainActor
func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<400 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

/// Answers as usual until it is told to stop, and then keeps every reader waiting until it is told to go on.
actor LateRepository: TripRepository {
    private let stored: any TripRepository
    private var isLate = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(_ stored: any TripRepository) { self.stored = stored }

    func hold() { isLate = true }

    func answer() {
        isLate = false
        waiting.forEach { $0.resume() }
        waiting = []
    }

    func logbook() async throws -> Logbook {
        if isLate { await withCheckedContinuation { waiting.append($0) } }
        return try await stored.logbook()
    }

    func add(_ trip: Trip) async throws { try await stored.add(trip) }
    func update(_ id: Trip.ID, _ change: @escaping @Sendable (inout Trip) -> Void) async throws -> Trip { try await stored.update(id, change) }
    func delete(_ id: Trip.ID) async throws { try await stored.delete(id) }
    func updateSettings(_ change: @escaping @Sendable (inout Settings) -> Void) async throws -> Settings { try await stored.updateSettings(change) }
    func startOver() async throws { try await stored.startOver() }
    func changes() async -> AsyncStream<Void> { await stored.changes() }
}
