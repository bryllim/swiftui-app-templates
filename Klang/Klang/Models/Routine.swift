import Foundation

struct RoutineItem: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var exercise: Exercise
    var sets: Int
    var reps: Int
    var rest: TimeInterval
    /// Where the dial starts the first time. After that the last session decides.
    var startingWeight: Weight

    static let setRange = 1...10
    static let repRange = 1...50
    /// Stops at 9:55 so the minutes always fit in one digit on the rest screen.
    static let restRange: ClosedRange<TimeInterval> = 0...595
    static let restStep: TimeInterval = 15
}

struct Routine: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var items: [RoutineItem]

    var setCount: Int { items.reduce(0) { $0 + $1.sets } }

    /// Rest plus about 45 seconds under the bar per set, to the nearest five minutes.
    var estimatedMinutes: Int {
        let seconds = items.reduce(0.0) { $0 + Double($1.sets) * ($1.rest + 45) }
        return max(5, Int((seconds / 300).rounded()) * 5)
    }

    /// "4 lifts, 15 sets, about 40 min".
    var summary: String {
        "\(items.count) \(items.count == 1 ? "lift" : "lifts"), \(setCount) \(setCount == 1 ? "set" : "sets"), about \(estimatedMinutes) min"
    }
}
