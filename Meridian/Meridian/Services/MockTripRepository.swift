import Foundation

/// A logbook in memory for previews, tests and debug launches. It can be slow, empty, or fail for a while
/// before it recovers.
actor MockTripRepository: TripRepository {
    enum Behaviour: Sendable {
        case normal
        /// Never answers, which holds a screen in its loading state.
        case stalled
        /// Reading throws this many times, then works.
        case failingReads(Int)
        /// Reading throws until this moment, so every screen fails on launch and a retry a little later works.
        case failingUntil(Date)
        /// Reading throws until it is told to start over.
        case unreadable
        /// The same, and starting over fails too.
        case stuck
        /// Reading works and every change throws.
        case failingWrites
    }

    private var stored: Logbook
    private var behaviour: Behaviour
    private var feed = ChangeFeed()

    init(_ logbook: Logbook, behaviour: Behaviour = .normal) {
        (stored, self.behaviour) = (logbook, behaviour)
    }

    func logbook() async throws -> Logbook {
        switch behaviour {
        case .normal, .failingWrites: return stored
        case .stalled:
            try await Task.sleep(for: .seconds(3_600))
            return stored
        case .failingUntil(let recovery):
            guard Date() >= recovery else { throw RepositoryError.unavailable }
            return stored
        case .failingReads(let remaining):
            guard remaining > 0 else { return stored }
            behaviour = .failingReads(remaining - 1)
            throw RepositoryError.unavailable
        case .unreadable, .stuck: throw RepositoryError.unreadable
        }
    }

    func add(_ trip: Trip) throws { try commit { $0.trips.append(trip) } }

    @discardableResult
    func update(_ id: Trip.ID, _ change: @escaping @Sendable (inout Trip) -> Void) throws -> Trip {
        try commit { try $0.update(id, change) }
    }

    func delete(_ id: Trip.ID) throws { try commit { try $0.remove(id) } }

    @discardableResult
    func updateSettings(_ change: @escaping @Sendable (inout Settings) -> Void) throws -> Settings {
        try commit {
            change(&$0.settings)
            return $0.settings
        }
    }

    func startOver() throws {
        switch behaviour {
        case .unreadable:
            (behaviour, stored) = (.normal, Logbook())
            feed.send()
        case .stuck: throw RepositoryError.unwritable
        default: throw RepositoryError.readable
        }
    }

    func changes() -> AsyncStream<Void> { feed.subscribe() }

    private func commit<Result>(_ change: (inout Logbook) throws -> Result) throws -> Result {
        switch behaviour {
        case .failingWrites: throw RepositoryError.unwritable
        case .unreadable, .stuck: throw RepositoryError.unreadable
        default: break
        }
        var next = stored
        let result = try change(&next)
        stored = next
        feed.send()
        return result
    }
}
