import Foundation
@testable import Basalt

/// Stands still.
struct FixedTime: TimeSource {
    var now: Date
    var timeZone: TimeZone
}

/// Thursday 12 March 2026, 4 pm in Manila.
enum Stage {
    static let zone = TimeZone(identifier: "Asia/Manila")!
    static let today = Day(2026, 3, 12)
    static let now = Date(today, hour: 16, timeZone: zone)
    static let time = FixedTime(now: now, timeZone: zone)
    static let thesis = Project(name: "Thesis", dailyAim: 90, stone: .egg)
    static let admin = Project(name: "Admin", stone: .wedge)

    static func session(_ project: Project = thesis, daysAgo: Int = 0, hour: Int = 9, minute: Int = 0, minutes: Double = 25, planned: Double = 25,
                        pause: Double = 0, note: String = "") -> Session {
        let start = Date(today - daysAgo, hour: hour, minute: minute, timeZone: zone)
        return Session(projectID: project.id, startedAt: start, endedAt: start + (minutes + pause) * 60, focused: minutes * 60, planned: planned * 60, note: note)
    }

    static func garden(_ sessions: [Session] = [session()]) -> Garden {
        Garden(projects: [thesis, admin], sessions: sessions, chosen: thesis.id)
    }

    static func temporaryFile() -> URL {
        URL.temporaryDirectory.appending(path: "basalt-tests/\(UUID().uuidString)/garden.json")
    }
}

extension LoadState {
    var isEmpty: Bool { if case .empty = self { true } else { false } }
    var failure: LoadFailure? { if case .failed(let failure) = self { failure } else { nil } }
}

/// Polls instead of sleeping a fixed time, so it is quick when things work.
@MainActor
func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<300 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

/// Remembers what it was asked to say, and when.
actor ReminderSpy: Reminder {
    private(set) var asked = 0
    private(set) var waiting: (title: String, moment: Date)?
    private let isAllowed: Bool

    init(isAllowed: Bool = true) { self.isAllowed = isAllowed }

    func ask() -> Bool {
        asked += 1
        return isAllowed
    }

    func say(_ title: String, _ body: String, at moment: Date, withSound: Bool) { waiting = (title, moment) }
    func cancel() { waiting = nil }
}

/// Answers as usual until it is told to stop, and then keeps every reader waiting until it is
/// told to go on.
actor LateRepository: GardenRepository {
    private let stored: MockGardenRepository
    private var isLate = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(_ garden: Garden) { stored = MockGardenRepository(garden) }

    func hold() { isLate = true }

    func answer() {
        isLate = false
        waiting.forEach { $0.resume() }
        waiting = []
    }

    func garden() async throws -> Garden {
        if isLate { await withCheckedContinuation { waiting.append($0) } }
        return try await stored.garden()
    }

    @discardableResult
    func update<Result: Sendable>(_ change: @escaping @Sendable (inout Garden) -> Result) async throws -> Result {
        try await stored.update(change)
    }

    func startOver() async throws { try await stored.startOver() }
    func changes() async -> AsyncStream<Void> { await stored.changes() }
}
