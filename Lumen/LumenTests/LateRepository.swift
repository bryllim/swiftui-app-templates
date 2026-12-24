@testable import Lumen

/// Answers as usual until it is told to stop, and then keeps every reader waiting until it is
/// told to go on. It holds one screen in its loading state in front of others that have loaded.
actor LateRepository: HabitRepository {
    private let stored: any HabitRepository
    private var isLate = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(_ stored: any HabitRepository) { self.stored = stored }

    func hold() { isLate = true }

    func answer() {
        isLate = false
        waiting.forEach { $0.resume() }
        waiting = []
    }

    func journal() async throws -> Journal {
        if isLate { await withCheckedContinuation { waiting.append($0) } }
        return try await stored.journal()
    }

    func add(_ habit: Habit) async throws { try await stored.add(habit) }
    func update(_ id: Habit.ID, _ change: @escaping @Sendable (inout Habit) -> Void) async throws -> Habit {
        try await stored.update(id, change)
    }
    func delete(_ id: Habit.ID) async throws { try await stored.delete(id) }
    func reorder(_ ids: [Habit.ID]) async throws { try await stored.reorder(ids) }
    func updateSettings(_ change: @escaping @Sendable (inout LumenSettings) -> Void) async throws -> LumenSettings {
        try await stored.updateSettings(change)
    }
    func replaceHabits(with habits: [Habit]) async throws { try await stored.replaceHabits(with: habits) }
    func startOver() async throws { try await stored.startOver() }
    func changes() async -> AsyncStream<Void> { await stored.changes() }
}
