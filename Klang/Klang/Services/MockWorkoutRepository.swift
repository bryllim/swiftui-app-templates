import Foundation

/// An in-memory store for previews, tests and the debug launch arguments. It can be told to misbehave.
actor MockWorkoutRepository: WorkoutRepository {
    enum Behaviour: Sendable, Equatable {
        case normal
        case slow(Duration)
        /// Never answers, so a loading state can be looked at for as long as needed.
        case stalled
        /// Cannot be read until it is started over.
        case failing
    }

    private(set) var data: WorkoutData
    private var behaviour: Behaviour

    init(data: WorkoutData = WorkoutData(), behaviour: Behaviour = .normal) {
        self.data = data
        self.behaviour = behaviour
    }

    func behave(_ behaviour: Behaviour) { self.behaviour = behaviour }

    private func respond() async throws {
        switch behaviour {
        case .normal: break
        case .slow(let delay): try await Task.sleep(for: delay)
        case .stalled: try await Task.sleep(for: .seconds(86_400))
        case .failing: throw RepositoryError.unreadable
        }
    }

    func routines() async throws -> [Routine] { try await respond(); return data.routines }
    func save(_ routine: Routine) async throws { try await respond(); data.upsert(routine) }
    func deleteRoutine(id: Routine.ID) async throws { try await respond(); data.routines.removeAll { $0.id == id } }

    func sessions() async throws -> [Session] { try await respond(); return data.sessions }
    func save(_ session: Session) async throws { try await respond(); data.upsert(session) }
    func deleteSession(id: Session.ID) async throws { try await respond(); data.sessions.removeAll { $0.id == id } }

    func exercises() async throws -> [Exercise] { try await respond(); return Exercise.library + data.customExercises }
    func add(_ exercise: Exercise) async throws { try await respond(); data.customExercises.append(exercise) }

    func activeSession() async throws -> ActiveSession? { try await respond(); return data.active }
    func saveActive(_ active: ActiveSession?) async throws { try await respond(); data.active = active }

    func preferences() async throws -> Preferences { try await respond(); return data.preferences }
    func save(_ preferences: Preferences) async throws { try await respond(); data.preferences = preferences }

    func startOver() throws {
        guard behaviour == .failing else { throw RepositoryError.stillReadable }
        data = WorkoutData()
        behaviour = .normal
    }
}
