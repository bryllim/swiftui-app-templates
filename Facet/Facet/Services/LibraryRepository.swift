import Foundation

enum RepositoryError: Error, Hashable, Sendable {
    /// The file is there and was handed over, and makes no sense. Reading it again will not help.
    case unreadable
    /// The phone would not hand the file over. That can pass.
    case unavailable
    /// The file was written by a later Facet, which can still read it.
    case fromNewerVersion
    /// Refused, because there is nothing wrong with the library that was to be put aside.
    case stillReadable
    case unwritable
    case deckMissing
    case cardMissing
}

/// The only door between view models and storage. Changes are edits to the stored value, never whole-value saves,
/// so two screens working on the same deck cannot overwrite each other.
protocol LibraryRepository: Sendable {
    func library() async throws -> Library
    @discardableResult
    func update<Result: Sendable>(_ change: @escaping @Sendable (inout Library) throws -> Result) async throws -> Result
    /// Puts a library that cannot be read aside, without deleting it, and begins an empty one. Throws for any other.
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
