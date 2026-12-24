import Foundation

/// An in-memory library for previews, tests and debug launches. It can be slow, or fail before recovering.
actor MockLibraryRepository: LibraryRepository {
    enum Behaviour: Sendable {
        case normal
        /// Never answers, which holds a screen in its loading state.
        case stalled
        /// Reading throws this many times, then works.
        case failingReads(Int)
        /// Reading throws until this moment, so a screen fails on launch and a person tapping Try again succeeds.
        case failingUntil(Date)
        /// The library is damaged, and stays so until it is put aside.
        case damaged
        /// Reading works; every change throws.
        case failingWrites
    }

    private var stored: Library
    private var behaviour: Behaviour
    private var feed = ChangeFeed()

    init(_ library: Library, behaviour: Behaviour = .normal) {
        stored = library
        self.behaviour = behaviour
    }

    func library() async throws -> Library {
        switch behaviour {
        case .normal, .failingWrites:
            return stored
        case .stalled:
            try await Task.sleep(for: .seconds(3_600))
            return stored
        case .failingUntil(let recovery):
            guard Date() >= recovery else { throw RepositoryError.unavailable }
            return stored
        case .damaged:
            throw RepositoryError.unreadable
        case .failingReads(let remaining):
            guard remaining > 0 else { return stored }
            behaviour = .failingReads(remaining - 1)
            throw RepositoryError.unavailable
        }
    }

    @discardableResult
    func update<Result: Sendable>(_ change: @escaping @Sendable (inout Library) throws -> Result) throws -> Result {
        switch behaviour {
        case .failingWrites: throw RepositoryError.unwritable
        case .damaged: throw RepositoryError.unreadable
        default: break
        }
        var next = stored
        let result = try change(&next)
        stored = next
        feed.send()
        return result
    }

    func startOver() throws {
        guard case .damaged = behaviour else { throw RepositoryError.stillReadable }
        (stored, behaviour) = (Library(), .normal)
        feed.send()
    }

    func changes() -> AsyncStream<Void> { feed.subscribe() }
}
