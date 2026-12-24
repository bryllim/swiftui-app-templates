import Foundation
@testable import Lumen

/// Thursday 12 March 2026, 9 pm in Manila.
enum Stage {
    static let zone = TimeZone(identifier: "Asia/Manila")!
    static let today = Day(2026, 3, 12)
    static let time = FixedTime(today, hour: 21, timeZone: zone)

    static func habit(_ name: String = "Read", _ schedule: Schedule = .daily, since daysAgo: Int = 5,
                      goal: Goal? = nil, lit: [Int] = []) -> Habit {
        var habit = Habit(name: name, part: .evening, goal: goal, schedule: schedule, startedOn: today - daysAgo)
        for day in lit { habit.light(on: today - day, at: FixedTime(today - day, hour: 20, timeZone: zone).now) }
        return habit
    }

    static func repository(_ habits: [Habit], _ behaviour: MockHabitRepository.Behaviour = .normal) -> MockHabitRepository {
        MockHabitRepository(Journal(habits: habits), behaviour: behaviour)
    }

    static func temporaryFile() -> URL {
        URL.temporaryDirectory.appending(path: "lumen-tests/\(UUID().uuidString)/journal.json")
    }
}

extension LoadState {
    var isEmpty: Bool { if case .empty = self { true } else { false } }
    var failure: LoadFailure? { if case .failed(let failure) = self { failure } else { nil } }
}

/// Polls instead of sleeping a fixed time, so it is quick when things work.
@MainActor
func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<200 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}
