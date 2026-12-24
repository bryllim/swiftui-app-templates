import Foundation

/// The four states a screen can be put in on purpose, for previews and for the debug launch arguments.
enum DemoState: String, CaseIterable, Sendable {
    case populated, empty, loading, error
}

extension AppContext {
    /// A complete, isolated copy of the app's world. Nothing it does reaches the disk.
    static func demo(_ state: DemoState = .populated, unit: WeightUnit = .kilograms, active: ActiveSession? = nil,
                     now: Date = Date()) -> AppContext {
        var data = state == .empty ? WorkoutData() : SeedData.make(now: now, calendar: .current)
        data.preferences.unit = unit
        data.active = state == .empty ? nil : active
        let behaviour: MockWorkoutRepository.Behaviour = switch state {
        case .populated, .empty: .normal
        case .loading: .stalled
        case .error: .failing
        }
        let device = QuietDevice()
        return AppContext(repository: MockWorkoutRepository(data: data, behaviour: behaviour), screen: device, alerts: device)
    }
}

extension ActiveSession {
    /// Part-way through squats. `rest` is how many seconds of a three-minute rest are left.
    static func demo(rest: TimeInterval? = nil, record: Bool = false, now: Date = Date()) -> ActiveSession {
        let data = SeedData.make(now: now, calendar: .current)
        let routine = data.routines.first ?? Routine(name: "Heavy squats", items: [])
        var active = SessionPlanner.begin(routine, sessions: data.sessions, preferences: data.preferences,
                                          now: now.addingTimeInterval(-26 * 60))
        for index in 0..<3 {
            let isTop = record && index == 2
            active.session.exercises[0].sets.append(LoggedSet(
                weight: isTop ? Weight(active.weight.value + 5, .kilograms) : active.weight, reps: 5, targetReps: 5,
                completedAt: now.addingTimeInterval(Double(index - 3) * 240)
            ))
        }
        if let rest {
            active.rest = RestTimer(startedAt: now.addingTimeInterval(rest - 180), duration: 180)
        }
        active.touchedAt = now
        return active
    }
}
