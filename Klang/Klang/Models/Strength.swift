import Foundation

/// Estimated one-rep max.
///
/// Epley: `weight × (1 + reps / 30)`. A single is taken at face value, since the formula would otherwise claim
/// you can lift 3% more than you just did. Sets above twelve reps return nil: past that the estimate says more
/// about conditioning than strength.
enum OneRepMax {
    static let maxReps = 12

    static func estimate(weight: Weight, reps: Int) -> Double? {
        guard reps >= 1, reps <= maxReps, !weight.isZero else { return nil }
        return reps == 1 ? weight.inKilograms : weight.inKilograms * (1 + Double(reps) / 30)
    }

    static func estimate(_ set: LoggedSet) -> Double? { estimate(weight: set.weight, reps: set.reps) }
}

enum RecordKind: String, Hashable, Sendable, CaseIterable {
    case heaviest, estimatedMax, mostReps

    var title: String {
        switch self {
        case .heaviest: "Heaviest set"
        case .estimatedMax: "Best estimated max"
        case .mostReps: "Most reps"
        }
    }
}

/// The best of everything so far for one exercise.
///
/// The first session of a lift sets a baseline and is not a record: there was nothing to beat. Ties are not
/// records either. Rep records only count for sets with no added weight, where reps are the only thing to push.
struct RecordBook: Sendable {
    private(set) var heaviest: LoggedSet?
    private(set) var bestEstimate: LoggedSet?
    private(set) var mostReps: LoggedSet?

    /// Which records `set` breaks against the book as it stands.
    func records(brokenBy set: LoggedSet) -> [RecordKind] {
        var broken: [RecordKind] = []
        if let heaviest, set.weight.isHeavier(than: heaviest.weight) { broken.append(.heaviest) }
        if let best = bestEstimate.flatMap(OneRepMax.estimate), let new = OneRepMax.estimate(set),
           new > best + Weight.tolerance {
            broken.append(.estimatedMax)
        }
        if set.weight.isZero, let mostReps, set.reps > mostReps.reps { broken.append(.mostReps) }
        return broken
    }

    mutating func add(_ set: LoggedSet) {
        guard set.reps > 0 else { return }
        if !set.weight.isZero, heaviest.map({ set.weight.isHeavier(than: $0.weight) }) ?? true { heaviest = set }
        if let new = OneRepMax.estimate(set), new > (bestEstimate.flatMap(OneRepMax.estimate) ?? 0) + Weight.tolerance {
            bestEstimate = set
        }
        if set.weight.isZero, set.reps > (mostReps?.reps ?? 0) { mostReps = set }
    }

    /// Replays the whole log in order and returns every set that was a record on the day it was done. Worked
    /// out rather than stored, so deleting a session puts its records back where they belong.
    static func recordSets(in sessions: [Session]) -> [LoggedSet.ID: [RecordKind]] {
        var books: [Exercise.ID: RecordBook] = [:]
        var result: [LoggedSet.ID: [RecordKind]] = [:]
        for session in sessions.sorted(by: { $0.startedAt < $1.startedAt }) {
            for entry in session.exercises {
                let isBaseline = books[entry.exercise.id] == nil
                var book = books[entry.exercise.id] ?? RecordBook()
                for set in entry.sets where set.reps > 0 {
                    let broken = isBaseline ? [] : book.records(brokenBy: set)
                    if !broken.isEmpty { result[set.id] = broken }
                    book.add(set)
                }
                if !entry.sets.isEmpty { books[entry.exercise.id] = book }
            }
        }
        return result
    }

    static func book(for exerciseID: Exercise.ID, in sessions: [Session]) -> RecordBook {
        var book = RecordBook()
        for set in sessions.sorted(by: { $0.startedAt < $1.startedAt })
            .flatMap(\.exercises).filter({ $0.exercise.id == exerciseID }).flatMap(\.sets) {
            book.add(set)
        }
        return book
    }
}
