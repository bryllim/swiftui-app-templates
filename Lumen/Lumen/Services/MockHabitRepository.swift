import Foundation

/// An in-memory journal for previews, tests and debug launches. It can be slow,
/// empty, or fail a chosen number of times before recovering.
actor MockHabitRepository: HabitRepository {
    enum Behaviour: Sendable {
        case normal
        /// Never answers, which holds a screen in its loading state.
        case stalled
        /// Reading throws this many times, then works.
        case failingReads(Int)
        /// Reading throws until this moment, so every screen fails on launch and
        /// a person tapping Retry a little later succeeds. Starting over works for as long
        /// as nothing has been read.
        case failingUntil(Date)
        /// Reading works; every change throws.
        case failingWrites
    }

    private var stored: Journal
    private var behaviour: Behaviour
    private var feed = ChangeFeed()

    init(_ journal: Journal, behaviour: Behaviour = .normal) {
        stored = journal
        self.behaviour = behaviour
    }

    func journal() async throws -> Journal {
        switch behaviour {
        case .normal, .failingWrites:
            return stored
        case .stalled:
            try await Task.sleep(for: .seconds(3_600))
            return stored
        case .failingUntil(let recovery):
            guard Date() >= recovery else { throw RepositoryError.unreadable }
            behaviour = .normal
            return stored
        case .failingReads(let remaining):
            guard remaining > 0 else { return stored }
            behaviour = .failingReads(remaining - 1)
            throw RepositoryError.unreadable
        }
    }

    func add(_ habit: Habit) throws {
        try commit { $0.add(habit) }
    }

    @discardableResult
    func update(_ id: Habit.ID, _ change: @escaping @Sendable (inout Habit) -> Void) throws -> Habit {
        try commit { try $0.update(id, change) }
    }

    func delete(_ id: Habit.ID) throws {
        try commit { try $0.remove(id) }
    }

    func reorder(_ ids: [Habit.ID]) throws {
        try commit { $0.reorder(ids) }
    }

    @discardableResult
    func updateSettings(_ change: @escaping @Sendable (inout LumenSettings) -> Void) throws -> LumenSettings {
        try commit {
            change(&$0.settings)
            return $0.settings
        }
    }

    func replaceHabits(with habits: [Habit]) throws {
        try commit { $0.habits = habits }
    }

    func startOver() throws {
        switch behaviour {
        case .normal, .stalled, .failingWrites, .failingReads(0): throw RepositoryError.stillReadable
        case .failingReads, .failingUntil: break
        }
        behaviour = .normal
        stored = Journal()
        feed.send()
    }

    func changes() -> AsyncStream<Void> {
        feed.subscribe()
    }

    private func commit<Result>(_ change: (inout Journal) throws -> Result) throws -> Result {
        if case .failingWrites = behaviour { throw RepositoryError.unwritable }
        var next = stored
        let result = try change(&next)
        stored = next
        feed.send()
        return result
    }
}
