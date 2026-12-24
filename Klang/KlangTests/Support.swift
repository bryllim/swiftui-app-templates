import Foundation
@testable import Klang

/// A clock the tests move by hand.
@MainActor
final class TestClock {
    var now: Date
    init(_ now: Date) { self.now = now }
    func advance(_ seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}

@MainActor
struct Bench {
    let repository: MockWorkoutRepository
    let device = QuietDevice()
    let clock: TestClock
    let context: AppContext

    init(_ data: WorkoutData = WorkoutData(), behaviour: MockWorkoutRepository.Behaviour = .normal,
         now: Date = Fixtures.noon) {
        repository = MockWorkoutRepository(data: data, behaviour: behaviour)
        let clock = TestClock(now)
        self.clock = clock
        context = AppContext(repository: repository, screen: device, alerts: device, calendar: Fixtures.calendar,
                             now: { clock.now })
    }
}

enum Fixtures {
    /// New York, so daylight saving is real: clocks go forward on 8 March 2026 and back on 1 November 2026.
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }()

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    static let noon = date(2026, 5, 20)
    static let squat = Exercise(id: "back-squat", name: "Back squat", equipment: .barbell)
    static let pullUp = Exercise(id: "pull-up", name: "Pull-up", equipment: .bodyweight)

    static func routine(_ name: String = "Heavy", sets: Int = 2, rest: TimeInterval = 90) -> Routine {
        Routine(name: name, items: [
            RoutineItem(exercise: squat, sets: sets, reps: 5, rest: rest, startingWeight: Weight(100, .kilograms)),
            RoutineItem(exercise: pullUp, sets: 1, reps: 8, rest: rest, startingWeight: .zero(.kilograms))
        ])
    }

    static func set(_ weight: Double, _ reps: Int, at date: Date = noon, target: Int = 5,
                    unit: WeightUnit = .kilograms) -> LoggedSet {
        LoggedSet(weight: Weight(weight, unit), reps: reps, targetReps: target, completedAt: date)
    }

    static func session(_ date: Date, routine: Routine? = nil, exercise: Exercise = squat, _ sets: [LoggedSet]) -> Session {
        Session(routineID: routine?.id, name: routine?.name ?? "Heavy", startedAt: date, endedAt: date.addingTimeInterval(3000),
                exercises: [SessionExercise(exercise: exercise, targetSets: sets.count, targetReps: 5, rest: 90,
                                            startingWeight: Weight(60, .kilograms), sets: sets)])
    }
}
