import Foundation

/// How the set on the dial compares with the same set last time.
enum Standing: Hashable, Sendable {
    case behind, level, ahead
}

/// Decides what the lifter should see next. No storage, no clock: everything comes in as an argument.
enum SessionPlanner {
    static func begin(_ routine: Routine, sessions: [Session], preferences: Preferences, now: Date) -> ActiveSession {
        let session = Session(routine: routine, startedAt: now)
        var active = ActiveSession(session: session, exerciseIndex: 0, weight: .zero(preferences.unit), reps: 0,
                                   rest: nil, touchedAt: now)
        load(&active, sessions: sessions, preferences: preferences)
        return active
    }

    /// Sets the dials for the current exercise: the weight just lifted, or failing that last session's.
    static func load(_ active: inout ActiveSession, sessions: [Session], preferences: Preferences) {
        guard let current = active.current else { return }
        active.reps = current.targetReps
        if let last = current.sets.last {
            active.weight = LoadStepper.snap(last.weight, exercise: current.exercise, preferences: preferences)
        } else {
            active.weight = openingWeight(for: current.exercise, starting: current.startingWeight,
                                          sessions: sessions, preferences: preferences)
        }
    }

    static func openingWeight(for exercise: Exercise, starting: Weight, sessions: [Session],
                              preferences: Preferences) -> Weight {
        let weight = previousSets(of: exercise.id, in: sessions).first?.weight ?? starting
        return LoadStepper.snap(weight, exercise: exercise, preferences: preferences)
    }

    /// Sets from the most recent session that included the exercise. Expects sessions newest first.
    static func previousSets(of id: Exercise.ID, in sessions: [Session]) -> [LoggedSet] {
        for session in sessions {
            let sets = session.exercises.filter { $0.exercise.id == id }.flatMap(\.sets)
            if !sets.isEmpty { return sets }
        }
        return []
    }

    /// The set to beat: the same set last time, or the last one if this session has gone further.
    static func rival(forSet index: Int, of id: Exercise.ID, in sessions: [Session]) -> LoggedSet? {
        let sets = previousSets(of: id, in: sessions)
        return sets.indices.contains(index) ? sets[index] : sets.last
    }

    /// More weight or more reps wins outright. When one is up and the other down, the estimated max decides.
    static func standing(weight: Weight, reps: Int, against rival: LoggedSet) -> Standing {
        let sameWeight = weight.isSame(as: rival.weight)
        if sameWeight { return reps == rival.reps ? .level : reps > rival.reps ? .ahead : .behind }
        let heavier = weight.isHeavier(than: rival.weight)
        if heavier && reps >= rival.reps { return .ahead }
        if !heavier && reps <= rival.reps { return .behind }
        guard let mine = OneRepMax.estimate(weight: weight, reps: reps), let theirs = OneRepMax.estimate(rival) else {
            return heavier ? .ahead : .behind
        }
        return abs(mine - theirs) <= Weight.tolerance ? .level : mine > theirs ? .ahead : .behind
    }

    /// 0 for a warm-up, 1 at or above the lifter's best. Sets how hot the ring glows, so it only has to feel right:
    /// 60% of the best estimate reads as easy, and everything below that is the same amount of easy.
    static func effort(weight: Weight, reps: Int, book: RecordBook) -> Double {
        let share: Double
        if let best = book.bestEstimate.flatMap(OneRepMax.estimate), !weight.isZero {
            share = weight.inKilograms * (1 + Double(reps) / 30) / best
        } else if let most = book.mostReps {
            share = Double(reps) / Double(most.reps)
        } else {
            return 0.35
        }
        return min(max((share - 0.6) / 0.4, 0), 1)
    }

    /// The next exercise with sets left, looking forward first and then wrapping to ones that were skipped.
    static func nextIncomplete(after index: Int, in session: Session) -> Int? {
        let count = session.exercises.count
        return (0..<count).map { (index + $0) % count }.first { !session.exercises[$0].isComplete }
    }
}
