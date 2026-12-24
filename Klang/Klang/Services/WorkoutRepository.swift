import Foundation

/// Everything the app knows, behind one door. Swap the implementation to sync with a server or HealthKit; the
/// view models never find out.
protocol WorkoutRepository: Sendable {
    func routines() async throws -> [Routine]
    /// Inserts, or replaces the routine with the same id in place.
    func save(_ routine: Routine) async throws
    func deleteRoutine(id: Routine.ID) async throws

    /// Finished sessions, newest first.
    func sessions() async throws -> [Session]
    func save(_ session: Session) async throws
    func deleteSession(id: Session.ID) async throws

    /// Built-in exercises plus any the lifter added.
    func exercises() async throws -> [Exercise]
    func add(_ exercise: Exercise) async throws

    /// The unfinished session, if there is one. Saving nil clears it.
    func activeSession() async throws -> ActiveSession?
    func saveActive(_ active: ActiveSession?) async throws

    func preferences() async throws -> Preferences
    func save(_ preferences: Preferences) async throws

    /// Puts an unreadable log to one side, where it is kept, and begins an empty one without the seed data. Any other
    /// log is refused, and if the file can't be moved nothing changes.
    func startOver() async throws
}

/// The whole data set as it sits on disk.
struct WorkoutData: Codable, Hashable, Sendable {
    /// Raise this when the file's shape changes, and convert older files in the repository.
    static let currentVersion = 1

    var version = WorkoutData.currentVersion
    var routines: [Routine] = []
    var sessions: [Session] = []
    var customExercises: [Exercise] = []
    var active: ActiveSession?
    var preferences = Preferences()

    mutating func upsert(_ routine: Routine) {
        if let index = routines.firstIndex(where: { $0.id == routine.id }) {
            routines[index] = routine
        } else {
            routines.append(routine)
        }
    }

    mutating func upsert(_ session: Session) {
        sessions.removeAll { $0.id == session.id }
        sessions.append(session)
        sessions.sort { $0.startedAt > $1.startedAt }
    }
}

enum RepositoryError: Error, Equatable {
    /// The file opened, but what is in it is damaged. Reading it again won't help. It is left alone.
    case unreadable
    /// The phone would not hand the file over just now. It may well be fine.
    case unavailable
    /// Saved by a later Klang, which can still open it.
    case fromNewerVersion
    /// The answer to starting over when the log opens perfectly well.
    case stillReadable
    case writeFailed
}
