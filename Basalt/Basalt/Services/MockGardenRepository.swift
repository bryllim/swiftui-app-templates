import Foundation

/// A garden in memory for previews, tests and debug launches. It can be slow, or fail and recover.
actor MockGardenRepository: GardenRepository {
    enum Behaviour: Sendable {
        case normal
        /// Never answers, which holds a screen in its loading state.
        case stalled
        /// Reading throws this many times, then works.
        case failingReads(Int)
        /// Reading throws until this long after the first try, so that every screen open at the time fails once.
        case failingAtFirst(Duration)
        /// Nothing can be read until it is started over.
        case damaged
        /// Reading works; every change throws.
        case failingWrites
    }

    private var stored: Garden
    private var behaviour: Behaviour
    private var feed = ChangeFeed()
    private var firstRead: ContinuousClock.Instant?

    init(_ garden: Garden, behaviour: Behaviour = .normal) {
        stored = garden
        self.behaviour = behaviour
    }

    func garden() async throws -> Garden {
        switch behaviour {
        case .normal, .failingWrites:
            return stored
        case .stalled:
            try await Task.sleep(for: .seconds(3_600))
            return stored
        case .failingReads(let remaining):
            guard remaining > 0 else { return stored }
            behaviour = .failingReads(remaining - 1)
            throw RepositoryError.unavailable
        case .damaged:
            throw RepositoryError.unreadable
        case .failingAtFirst(let period):
            let first = firstRead ?? .now
            firstRead = first
            guard .now - first > period else { throw RepositoryError.unavailable }
            return stored
        }
    }

    @discardableResult
    func update<Result: Sendable>(_ change: @escaping @Sendable (inout Garden) -> Result) throws -> Result {
        if case .failingWrites = behaviour { throw RepositoryError.unwritable }
        if case .damaged = behaviour { throw RepositoryError.unreadable }
        let result = change(&stored)
        feed.send()
        return result
    }

    /// From here on it is as if the file had been spoiled.
    func damage() { behaviour = .damaged }

    func startOver() throws {
        guard case .damaged = behaviour else { throw RepositoryError.stillReadable }
        (stored, behaviour) = (Garden(), .normal)
        feed.send()
    }

    func changes() -> AsyncStream<Void> { feed.subscribe() }
}
