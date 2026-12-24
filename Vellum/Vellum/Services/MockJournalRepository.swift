import Foundation

/// An in-memory journal for previews, tests and the `-state` launch argument.
actor MockJournalRepository: JournalRepository {
    enum Behaviour: Equatable, Sendable {
        case normal
        /// Never answers, which holds a screen in its loading state.
        case stalled
        case slow(Duration)
        /// Neither reads nor writes, whatever is tried.
        case failing
        /// Fails this many reads, then recovers. For exercising Retry.
        case failingReads(Int)
        /// Fails every read until this moment. Several screens can share one journal and all fail.
        /// Starting over works for as long as nothing has been read.
        case failingReadsUntil(Date)
        case failingWrites
    }

    private var shelf: [UUID: Entry]
    private var drafts: [String: Draft]
    private var behaviour: Behaviour
    private var broadcaster = ChangeBroadcaster()

    init(_ entries: [Entry] = [], drafts: [DraftTarget: Draft] = [:], behaviour: Behaviour = .normal) {
        shelf = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { _, later in later })
        self.drafts = Dictionary(uniqueKeysWithValues: drafts.map { ($0.key.key, $0.value) })
        self.behaviour = behaviour
    }

    func behave(_ behaviour: Behaviour) { self.behaviour = behaviour }

    func entries() async throws -> [Entry] {
        try await answerRead()
        return shelf.values.sorted(by: Entry.newestFirst)
    }

    func save(_ entry: Entry) async throws {
        try answerWrite()
        shelf[entry.id] = entry
        broadcaster.send(.entries)
    }

    func delete(id: UUID) async throws {
        try answerWrite()
        guard shelf.removeValue(forKey: id) != nil else { throw JournalFailure.missing }
        broadcaster.send(.entries)
    }

    func draft(for target: DraftTarget) async throws -> Draft? {
        try await answerRead()
        return drafts[target.key]
    }

    func saveDraft(_ draft: Draft, for target: DraftTarget) async throws {
        try answerWrite()
        drafts[target.key] = draft
        broadcaster.send(.drafts)
    }

    func discardDraft(for target: DraftTarget) async throws {
        try answerWrite()
        if drafts.removeValue(forKey: target.key) != nil { broadcaster.send(.drafts) }
    }

    func startOver() async throws {
        switch behaviour {
        case .normal, .stalled, .slow, .failingWrites, .failingReads(0): throw JournalFailure.stillReadable
        case .failing: throw JournalFailure.unwritable
        case .failingReads, .failingReadsUntil: break
        }
        behaviour = .normal
        shelf = [:]
        broadcaster.send(.entries)
    }

    func changes() -> AsyncStream<JournalChange> {
        broadcaster.listen { [weak self] id in Task { await self?.stopListening(id) } }
    }

    private func stopListening(_ id: UUID) { broadcaster.remove(id) }

    private func answerRead() async throws {
        switch behaviour {
        case .normal, .failingWrites: return
        case .stalled: try await Task.sleep(for: .seconds(86_400))
        case .slow(let delay): try await Task.sleep(for: delay)
        case .failing: throw JournalFailure.unreadable
        case .failingReads(let count):
            guard count > 0 else { return }
            behaviour = .failingReads(count - 1)
            throw JournalFailure.unreadable
        case .failingReadsUntil(let recovery):
            if Date() < recovery { throw JournalFailure.unreadable }
            behaviour = .normal
        }
    }

    private func answerWrite() throws {
        if behaviour == .failingWrites || behaviour == .failing { throw JournalFailure.unwritable }
    }
}
