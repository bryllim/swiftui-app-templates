import Foundation

enum ProgressMetric: String, CaseIterable, Hashable, Sendable {
    case estimatedMax, volume

    var title: String { self == .estimatedMax ? "Estimated max" : "Volume" }
}

enum ProgressRange: String, CaseIterable, Hashable, Sendable {
    case eightWeeks, sixMonths, all

    var title: String {
        switch self {
        case .eightWeeks: "8 weeks"
        case .sixMonths: "6 months"
        case .all: "All"
        }
    }

    /// Calendar arithmetic, not `86_400 × days`, so the edge does not drift by an hour across a clock change.
    func start(from now: Date, calendar: Calendar) -> Date? {
        switch self {
        case .eightWeeks: calendar.date(byAdding: .weekOfYear, value: -8, to: now)
        case .sixMonths: calendar.date(byAdding: .month, value: -6, to: now)
        case .all: nil
        }
    }
}

/// One session's result for one exercise.
struct ProgressPoint: Identifiable, Hashable, Sendable {
    let id: Session.ID
    let date: Date
    let kilograms: Double
    let bestSet: LoggedSet
    let isRecord: Bool
}

struct ExerciseRecord: Identifiable, Hashable, Sendable {
    let kind: RecordKind
    let set: LoggedSet
    var id: RecordKind { kind }
}

struct ExerciseHistory: Identifiable, Sendable {
    let exercise: Exercise
    let estimates: [ProgressPoint]
    let volumes: [ProgressPoint]
    let records: [ExerciseRecord]
    let sessionCount: Int

    var id: Exercise.ID { exercise.id }

    /// Bodyweight lifts have no estimated max to chart, only volume when weight was added.
    func points(for metric: ProgressMetric) -> [ProgressPoint] {
        metric == .estimatedMax ? estimates : volumes
    }

    /// One history per exercise ever logged, most often trained first.
    static func all(from sessions: [Session]) -> [ExerciseHistory] {
        let finished = sessions.sorted { $0.startedAt < $1.startedAt }
        let recordSets = RecordBook.recordSets(in: finished)
        var exercises: [Exercise.ID: Exercise] = [:]
        var entries: [Exercise.ID: [(session: Session, sets: [LoggedSet])]] = [:]
        for session in finished {
            var merged: [Exercise.ID: [LoggedSet]] = [:]
            for entry in session.exercises where !entry.sets.isEmpty {
                exercises[entry.exercise.id] = entry.exercise
                merged[entry.exercise.id, default: []] += entry.sets
            }
            for (id, sets) in merged { entries[id, default: []].append((session, sets)) }
        }
        return exercises.values.map { exercise in
            history(of: exercise, entries: entries[exercise.id] ?? [], recordSets: recordSets, sessions: finished)
        }
        .sorted { ($0.sessionCount, $1.exercise.name) > ($1.sessionCount, $0.exercise.name) }
    }

    private static func history(
        of exercise: Exercise, entries: [(session: Session, sets: [LoggedSet])],
        recordSets: [LoggedSet.ID: [RecordKind]], sessions: [Session]
    ) -> ExerciseHistory {
        var estimates: [ProgressPoint] = [], volumes: [ProgressPoint] = []
        for (session, sets) in entries {
            let ranked = sets.compactMap { set in OneRepMax.estimate(set).map { (set, $0) } }
            if let (best, value) = ranked.max(by: { $0.1 < $1.1 }) {
                let isRecord = sets.contains { recordSets[$0.id]?.contains(.estimatedMax) == true }
                estimates.append(ProgressPoint(id: session.id, date: session.startedAt, kilograms: value,
                                               bestSet: best, isRecord: isRecord))
            }
            let volume = sets.reduce(0) { $0 + $1.volumeInKilograms }
            if volume > 0, let top = sets.max(by: { $0.volumeInKilograms < $1.volumeInKilograms }) {
                let isBest = volume > (volumes.map(\.kilograms).max() ?? .infinity)
                volumes.append(ProgressPoint(id: session.id, date: session.startedAt, kilograms: volume,
                                             bestSet: top, isRecord: isBest))
            }
        }
        let book = RecordBook.book(for: exercise.id, in: sessions)
        let records = [
            book.heaviest.map { ExerciseRecord(kind: .heaviest, set: $0) },
            book.bestEstimate.map { ExerciseRecord(kind: .estimatedMax, set: $0) },
            book.mostReps.map { ExerciseRecord(kind: .mostReps, set: $0) }
        ].compactMap { $0 }
        return ExerciseHistory(exercise: exercise, estimates: estimates, volumes: volumes, records: records,
                               sessionCount: entries.count)
    }
}
