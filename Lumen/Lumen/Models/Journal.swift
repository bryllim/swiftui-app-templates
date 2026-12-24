import Foundation

enum AppearanceChoice: String, CaseIterable, Codable, Sendable, Identifiable {
    case system, dark, light
    var id: String { rawValue }
}

struct LumenSettings: Hashable, Codable, Sendable {
    var rolloverHour = 3
    var firstWeekday = Weekday.monday
    var appearance = AppearanceChoice.system
    var hapticsEnabled = true
}

/// Everything Lumen knows, and the only thing it writes to disk.
struct Journal: Hashable, Codable, Sendable {
    /// Raise this when the file's shape changes, and convert older files in the repository.
    static let currentVersion = 1

    var version = Journal.currentVersion
    /// In the order the habits are shown.
    var habits: [Habit] = []
    var settings = LumenSettings()

    func habit(_ id: Habit.ID) -> Habit? {
        habits.first { $0.id == id }
    }

    mutating func add(_ habit: Habit) {
        habits.append(habit)
    }

    @discardableResult
    mutating func update(_ id: Habit.ID, _ change: (inout Habit) -> Void) throws -> Habit {
        guard let index = habits.firstIndex(where: { $0.id == id }) else { throw RepositoryError.habitMissing }
        change(&habits[index])
        return habits[index]
    }

    mutating func remove(_ id: Habit.ID) throws {
        guard let index = habits.firstIndex(where: { $0.id == id }) else { throw RepositoryError.habitMissing }
        habits.remove(at: index)
    }

    /// Applies an order. Habits missing from `ids` keep their relative order at the
    /// end, so a stale list from one screen can never drop a habit.
    mutating func reorder(_ ids: [Habit.ID]) {
        let rank = Dictionary(ids.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        habits = habits.enumerated()
            .sorted { (rank[$0.element.id] ?? ids.count + $0.offset) < (rank[$1.element.id] ?? ids.count + $1.offset) }
            .map(\.element)
    }
}

enum RepositoryError: Error, Equatable, Sendable {
    /// The file opened, but what is in it is damaged. Reading it again won't help.
    case unreadable
    /// The phone would not hand the file over just now. It may well be fine.
    case unavailable
    /// Saved by a later Lumen, which can still open it.
    case fromNewerVersion
    /// The answer to starting over when the journal opens perfectly well.
    case stillReadable
    case unwritable, habitMissing
}
