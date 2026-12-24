import Foundation

enum RepositoryError: Error, Hashable, Sendable {
    /// The file is here and was read, but it is damaged.
    case unreadable
    /// The phone would not hand the file over. It may the next time.
    case unavailable
    /// Saving over it could lose what this version cannot see.
    case fromNewerVersion
    case unwritable
    /// Starting over was refused, because the garden opens.
    case stillReadable
}

/// The only door between view models and storage.
///
/// A change is an edit to the stored value and not a save of the whole of it, so two screens at
/// work on the same garden cannot overwrite each other.
protocol GardenRepository: Sendable {
    func garden() async throws -> Garden
    @discardableResult
    func update<Result: Sendable>(_ change: @escaping @Sendable (inout Garden) -> Result) async throws -> Result
    /// Puts an unreadable garden to one side, where it is kept, and begins an empty one without the samples.
    /// Anything else is refused, and then nothing has changed.
    func startOver() async throws
    /// Yields once after every successful change.
    func changes() async -> AsyncStream<Void>
}

/// Fans one "something changed" signal out to every listening screen.
struct ChangeFeed {
    private var listeners: [AsyncStream<Void>.Continuation] = []

    mutating func subscribe() -> AsyncStream<Void> {
        // Listeners reload everything, so a backlog of more than one signal is waste.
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
