import Foundation

/// The part of the body a lift mostly works. Used to divide up the week, so each lift has exactly one.
enum MuscleGroup: String, CaseIterable, Hashable, Sendable {
    case legs, back, chest, shoulders, arms
    /// Exercises the lifter added, which say nothing about what they work.
    case other

    var name: String { rawValue.capitalized }
}

extension Exercise {
    /// Looked up rather than stored, so correcting it here also corrects everything already logged.
    var muscleGroup: MuscleGroup {
        switch id {
        case "back-squat", "front-squat", "hip-thrust", "bulgarian-split-squat", "leg-press", "leg-curl", "calf-raise",
             "kettlebell-swing", "goblet-squat", "romanian-deadlift": .legs
        case "deadlift", "power-clean", "barbell-row", "one-arm-row", "pull-up", "lat-pulldown": .back
        case "bench-press", "incline-dumbbell-press", "push-up", "dip": .chest
        case "overhead-press", "push-press", "turkish-get-up": .shoulders
        case "hammer-curl": .arms
        default: .other
        }
    }
}

/// Weight moved in the last seven days, next to what is normal for this lifter.
///
/// Seven days and not a calendar week: a gauge that falls to nothing every Monday says more about Monday than
/// about training.
struct WeekLoad: Hashable, Sendable {
    struct Share: Identifiable, Hashable, Sendable {
        let group: MuscleGroup
        let kilograms: Double
        var id: MuscleGroup { group }
    }

    /// Heaviest first. Groups with nothing lifted are left out.
    let shares: [Share]
    /// The weekly average of the four weeks before this one, or nil when there is nothing before it.
    let usual: Double?

    var total: Double { shares.reduce(0) { $0 + $1.kilograms } }

    init(sessions: [Session], now: Date, calendar: Calendar) {
        let start = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        let earlier = calendar.date(byAdding: .day, value: -35, to: now) ?? now
        var sums: [MuscleGroup: Double] = [:]
        for entry in sessions.filter({ $0.startedAt > start && $0.startedAt <= now }).flatMap(\.exercises) {
            sums[entry.exercise.muscleGroup, default: 0] += entry.sets.reduce(0) { $0 + $1.volumeInKilograms }
        }
        shares = sums.filter { $0.value > 0 }.map { Share(group: $0.key, kilograms: $0.value) }
            .sorted { ($0.kilograms, $1.group.rawValue) > ($1.kilograms, $0.group.rawValue) }
        let before = sessions.filter { $0.startedAt > earlier && $0.startedAt <= start }.reduce(0) { $0 + $1.volumeInKilograms }
        usual = before > 0 ? before / 4 : nil
    }

    /// The end of the scale. A usual week reads about three quarters of the way round, and a big one never runs
    /// off the end.
    var fullScale: Double { max((usual ?? total) * 1.35, total * 1.06, 1) }

    /// Where the pointer stands, from 0 to 1.
    var reading: Double { total / fullScale }

    /// How hard the week has been, from 0 to 1: a usual week is hot, a light one only warm.
    var effort: Double { min(total / max(usual ?? total, 1), 1.12) / 1.12 }

    /// Change from a usual week, as a share of it.
    var change: Double? { usual.map { total / $0 - 1 } }
}
