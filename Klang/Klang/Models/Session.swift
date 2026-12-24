import Foundation

struct LoggedSet: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var weight: Weight
    var reps: Int
    var targetReps: Int
    var completedAt: Date

    var madeTarget: Bool { reps >= targetReps }
    var volumeInKilograms: Double { weight.inKilograms * Double(reps) }
}

/// One lift within a session. Carries its own copy of the exercise and targets, so editing a routine later
/// never rewrites what was done.
struct SessionExercise: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var exercise: Exercise
    var targetSets: Int
    var targetReps: Int
    var rest: TimeInterval
    var startingWeight: Weight
    var sets: [LoggedSet] = []

    var isComplete: Bool { sets.count >= targetSets }
}

struct Session: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var routineID: UUID?
    var name: String
    var startedAt: Date
    var endedAt: Date?
    var exercises: [SessionExercise]

    var allSets: [LoggedSet] { exercises.flatMap(\.sets) }
    var volumeInKilograms: Double { allSets.reduce(0) { $0 + $1.volumeInKilograms } }
    var isComplete: Bool { exercises.allSatisfy(\.isComplete) }

    /// Elapsed time, from absolute dates, so a clock change in the middle does not add an hour.
    var duration: TimeInterval { max(0, (endedAt ?? startedAt).timeIntervalSince(startedAt)) }

    init(id: UUID = UUID(), routineID: UUID?, name: String, startedAt: Date, endedAt: Date? = nil,
         exercises: [SessionExercise]) {
        self.id = id
        self.routineID = routineID
        self.name = name
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.exercises = exercises
    }

    init(routine: Routine, startedAt: Date) {
        self.init(routineID: routine.id, name: routine.name, startedAt: startedAt, exercises: routine.items.map {
            SessionExercise(exercise: $0.exercise, targetSets: $0.sets, targetReps: $0.reps, rest: $0.rest,
                            startingWeight: $0.startingWeight)
        })
    }

    /// Someone who walks out and presses Finish the next morning did not train for fourteen hours. If the last
    /// set is long past, the session ends shortly after it.
    func endDate(finishingAt now: Date) -> Date {
        guard let last = allSets.map(\.completedAt).max() else { return now }
        return now.timeIntervalSince(last) > Self.forgottenAfter ? last.addingTimeInterval(Self.cooldown) : now
    }

    private static let forgottenAfter: TimeInterval = 45 * 60
    private static let cooldown: TimeInterval = 5 * 60
}

/// The session in progress, with everything needed to put the lifter back exactly where they were.
struct ActiveSession: Identifiable, Codable, Hashable, Sendable {
    var session: Session
    var exerciseIndex: Int
    var weight: Weight
    var reps: Int
    var rest: RestTimer?
    var touchedAt: Date

    var id: UUID { session.id }

    var current: SessionExercise? {
        session.exercises.indices.contains(exerciseIndex) ? session.exercises[exerciseIndex] : nil
    }

    /// Recent enough that opening the app should go straight back to the bar.
    func isFresh(at now: Date) -> Bool { now.timeIntervalSince(touchedAt) < 3 * 60 * 60 }
}
