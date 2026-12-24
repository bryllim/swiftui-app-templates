import Foundation

enum RepositoryError: Error, Hashable, Sendable {
    /// The file is there and could not be opened just now.
    case unavailable
    /// The file opened, and what is in it makes no sense to this version.
    case unreadable
    case unwritable, tripMissing
    /// Asked to put aside a file that can be read.
    case readable
}

/// The only door between view models and storage.
///
/// Changes are edits to the stored value, not saves of a whole one, so two screens working on the same trip
/// cannot undo each other.
protocol TripRepository: Sendable {
    func logbook() async throws -> Logbook
    func add(_ trip: Trip) async throws
    @discardableResult
    func update(_ id: Trip.ID, _ change: @escaping @Sendable (inout Trip) -> Void) async throws -> Trip
    func delete(_ id: Trip.ID) async throws
    @discardableResult
    func updateSettings(_ change: @escaping @Sendable (inout Settings) -> Void) async throws -> Settings
    /// Puts a file that cannot be read aside, whole, and begins with no trips. Refuses if it can be read.
    func startOver() async throws
    /// Yields once after every successful change.
    func changes() async -> AsyncStream<Void>
}

extension Logbook {
    mutating func update(_ id: Trip.ID, _ change: (inout Trip) -> Void) throws -> Trip {
        guard let index = trips.firstIndex(where: { $0.id == id }) else { throw RepositoryError.tripMissing }
        change(&trips[index])
        return trips[index]
    }

    mutating func remove(_ id: Trip.ID) throws {
        guard let index = trips.firstIndex(where: { $0.id == id }) else { throw RepositoryError.tripMissing }
        trips.remove(at: index)
    }
}

/// Fans one "something changed" signal out to every listening screen.
struct ChangeFeed {
    private var listeners: [AsyncStream<Void>.Continuation] = []

    mutating func subscribe() -> AsyncStream<Void> {
        // Listeners read everything again, so more than one waiting signal is waste.
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        listeners.append(continuation)
        return stream
    }

    mutating func send() {
        listeners.removeAll { listener in
            if case .terminated = listener.yield(()) { return true }
            return false
        }
    }
}
