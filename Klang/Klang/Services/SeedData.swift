import Foundation

/// The believable history a first launch opens with: 22 weeks of a four-day lifter, including a deload, a week
/// off, missed reps and one very long routine name. Deterministic for a given date, so screenshots repeat.
enum SeedData {
    static func make(now: Date, calendar: Calendar) -> WorkoutData {
        let routines = routines()
        var data = WorkoutData(routines: routines)
        for week in 0..<weeks where week != weekOff {
            for (slot, day) in [(0, 0), (1, 1), (2, 3), (3, 5)] {
                // The quick one at the weekend is the first to be skipped.
                if slot == 3, week % 3 != 0 { continue }
                let daysAgo = (weeks - 1 - week) * 7 + (6 - day)
                guard daysAgo > 0, let date = calendar.date(byAdding: .day, value: -daysAgo, to: now),
                      let start = calendar.date(bySettingHour: 6 + slot * 4 % 13, minute: (week * 7 + slot * 11) % 60,
                                                second: 0, of: date) else { continue }
                data.upsert(session(of: routines[slot], week: week, start: start))
            }
        }
        return data
    }

    private static let weeks = 22
    private static let weekOff = 13

    private static func item(_ id: String, _ sets: Int, _ reps: Int, rest: TimeInterval, _ kilograms: Double) -> RoutineItem? {
        Exercise.library.first { $0.id == id }.map {
            RoutineItem(exercise: $0, sets: sets, reps: reps, rest: rest, startingWeight: Weight(kilograms, .kilograms))
        }
    }

    static func routines() -> [Routine] {
        [
            Routine(name: "Heavy squats", items: [
                item("back-squat", 5, 5, rest: 180, 100), item("romanian-deadlift", 3, 8, rest: 120, 80),
                item("leg-press", 3, 12, rest: 90, 140), item("calf-raise", 4, 15, rest: 60, 60)
            ].compactMap { $0 }),
            Routine(name: "Press day", items: [
                item("bench-press", 5, 5, rest: 150, 52.5), item("overhead-press", 3, 8, rest: 120, 32.5),
                item("incline-dumbbell-press", 3, 10, rest: 90, 16), item("dip", 3, 10, rest: 90, 0)
            ].compactMap { $0 }),
            Routine(name: "Deadlift and pull", items: [
                item("deadlift", 3, 5, rest: 210, 120), item("barbell-row", 4, 8, rest: 120, 60),
                item("pull-up", 4, 8, rest: 120, 0), item("hammer-curl", 3, 12, rest: 60, 12)
            ].compactMap { $0 }),
            Routine(name: "Short one before work, no rack", items: [
                item("kettlebell-swing", 5, 15, rest: 60, 20), item("goblet-squat", 4, 10, rest: 75, 16),
                item("push-up", 3, 20, rest: 45, 0)
            ].compactMap { $0 })
        ]
    }

    /// Kilograms added per week of training, before snapping to what the gym can load.
    private static let weeklyGain: [String: Double] = [
        "back-squat": 1.35, "romanian-deadlift": 1.1, "leg-press": 2.4, "calf-raise": 1, "bench-press": 0.72,
        "overhead-press": 0.42, "incline-dumbbell-press": 0.35, "deadlift": 1.75, "barbell-row": 0.65,
        "hammer-curl": 0.2, "kettlebell-swing": 0.2, "goblet-squat": 0.2
    ]

    /// Good and bad days, as a multiplier on the week's gain. Real progress is not a ruler line.
    private static let form: [Double] = [0, 0.6, 1, 0.4, 1.1, 0.7, 1.2, 0.5, 1, 1.3, 0.8]

    private static func session(of routine: Routine, week: Int, start: Date) -> Session {
        var session = Session(routine: routine, startedAt: start)
        var clock = start.addingTimeInterval(360)
        // Lost ground after the week off, and a lighter deload before it.
        let trained = Double(week) - (week > weekOff ? 2.5 : 0)
        let deload = week == 7 || week == weekOff - 1
        for index in session.exercises.indices {
            let entry = session.exercises[index]
            let gain = (weeklyGain[entry.exercise.id] ?? 0) * (trained - 1 + form[(week + index * 3) % form.count])
            let raw = (entry.startingWeight.value + max(0, gain)) * (deload ? 0.85 : 1)
            let weight = LoadStepper.snap(Weight(raw, .kilograms), exercise: entry.exercise, preferences: Preferences())
            for set in 0..<entry.targetSets {
                let last = set == entry.targetSets - 1
                let tired = last && !deload && (week + index) % 4 == 1
                let bonus = weight.isZero ? Int(trained / 5) : 0
                clock.addTimeInterval(entry.rest + 40 + Double((set * 13 + week * 5) % 30))
                session.exercises[index].sets.append(LoggedSet(
                    weight: weight, reps: entry.targetReps + bonus - (tired ? 1 + week % 2 : 0),
                    targetReps: entry.targetReps, completedAt: clock
                ))
            }
        }
        session.endedAt = clock.addingTimeInterval(240)
        return session
    }
}
