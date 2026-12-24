import Foundation

/// The only door between view models and storage.
///
/// Changes are expressed as edits to the stored value, not as whole-value saves,
/// so two screens working on the same habit cannot overwrite each other.
protocol HabitRepository: Sendable {
    func journal() async throws -> Journal
    func add(_ habit: Habit) async throws
    @discardableResult
    func update(_ id: Habit.ID, _ change: @escaping @Sendable (inout Habit) -> Void) async throws -> Habit
    func delete(_ id: Habit.ID) async throws
    func reorder(_ ids: [Habit.ID]) async throws
    @discardableResult
    func updateSettings(_ change: @escaping @Sendable (inout LumenSettings) -> Void) async throws -> LumenSettings
    /// Replaces every habit, keeping settings. Used to clear or restore the samples.
    func replaceHabits(with habits: [Habit]) async throws
    /// Puts an unreadable journal to one side, where it is kept, and begins an empty one without the samples.
    /// Any other journal is refused, and if the file can't be moved nothing changes.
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
