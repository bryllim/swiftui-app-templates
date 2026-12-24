import Foundation

/// Where the journal lives. View models know this protocol and nothing beneath it, so moving to
/// SwiftData, CloudKit or a server means writing one new conformance.
protocol JournalRepository: Sendable {
    /// Every entry, newest first.
    func entries() async throws -> [Entry]
    /// Inserts, or replaces the entry with the same id.
    func save(_ entry: Entry) async throws
    func delete(id: UUID) async throws

    func draft(for target: DraftTarget) async throws -> Draft?
    func saveDraft(_ draft: Draft, for target: DraftTarget) async throws
    func discardDraft(for target: DraftTarget) async throws

    /// Puts an unreadable journal to one side, where it is kept, and begins one with no pages, not even the samples.
    /// Drafts stay. Any other journal is refused, and if the file can't be moved nothing changes.
    func startOver() async throws

    /// Reports every change, so open screens can catch up.
    func changes() async -> AsyncStream<JournalChange>
}

/// Told apart because drafts change with every keystroke, and most screens don't show them.
enum JournalChange: Sendable { case entries, drafts }

enum JournalFailure: Error, Equatable, Sendable {
    /// The file opened, but what is in it is damaged. Reading it again won't help.
    case unreadable
    /// The phone would not hand the file over just now. It may well be fine.
    case unavailable
    /// Saved by a later Vellum, which can still open it.
    case fromNewerVersion
    /// The answer to starting over when the journal opens perfectly well.
    case stillReadable
    case unwritable
    case missing
}

/// Hands each change to any number of listeners.
struct ChangeBroadcaster: Sendable {
    private var listeners: [UUID: AsyncStream<JournalChange>.Continuation] = [:]

    mutating func listen(onEnd: @escaping @Sendable (UUID) -> Void) -> AsyncStream<JournalChange> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: JournalChange.self)
        continuation.onTermination = { _ in onEnd(id) }
        listeners[id] = continuation
        return stream
    }

    mutating func remove(_ id: UUID) { listeners[id] = nil }

    func send(_ change: JournalChange) { listeners.values.forEach { $0.yield(change) } }
}
