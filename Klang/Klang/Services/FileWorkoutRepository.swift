import Foundation

/// One JSON file in Application Support, written atomically. Small enough to read whole, simple enough to debug
/// by opening it.
actor FileWorkoutRepository: WorkoutRepository {
    private let url: URL
    private let seed: @Sendable () -> WorkoutData
    private var cache: WorkoutData?

    /// `seed` supplies the first-launch data. It runs only when no file exists.
    init(url: URL, seed: @escaping @Sendable () -> WorkoutData = { WorkoutData() }) {
        self.url = url
        self.seed = seed
    }

    static var defaultURL: URL {
        URL.applicationSupportDirectory.appending(path: "Klang", directoryHint: .isDirectory)
            .appending(path: "workouts.json")
    }

    // MARK: Disk

    private func load() throws -> WorkoutData {
        if let cache { return cache }
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
            let fresh = seed()
            try write(fresh)
            return fresh
        }
        let data = try read()
        cache = data
        return data
    }

    /// Never falls back to an empty log: the next save would overwrite years of training.
    private func read() throws -> WorkoutData {
        guard let bytes = try? Data(contentsOf: url) else { throw RepositoryError.unavailable }
        // Looked at first and by itself, because a later Klang may have changed everything else.
        if let stamp = try? JSONDecoder().decode(VersionStamp.self, from: bytes), stamp.version > WorkoutData.currentVersion {
            throw RepositoryError.fromNewerVersion
        }
        guard let data = try? JSONDecoder().decode(WorkoutData.self, from: bytes) else { throw RepositoryError.unreadable }
        return data
    }

    private struct VersionStamp: Decodable {
        var version: Int
    }

    private func write(_ data: WorkoutData) throws {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            // Readable while the phone is locked after first unlock, so a set logged from a locked screen is not lost.
            try JSONEncoder().encode(data).write(
                to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        } catch {
            throw RepositoryError.writeFailed
        }
        // Only after the write succeeds, so memory never claims something the disk does not have.
        cache = data
    }

    private func update(_ change: (inout WorkoutData) -> Void) throws {
        var data = try load()
        change(&data)
        try write(data)
    }

    // MARK: WorkoutRepository

    func routines() throws -> [Routine] { try load().routines }
    func save(_ routine: Routine) throws { try update { $0.upsert(routine) } }
    func deleteRoutine(id: Routine.ID) throws { try update { $0.routines.removeAll { $0.id == id } } }

    func sessions() throws -> [Session] { try load().sessions }
    func save(_ session: Session) throws { try update { $0.upsert(session) } }
    func deleteSession(id: Session.ID) throws { try update { $0.sessions.removeAll { $0.id == id } } }

    func exercises() throws -> [Exercise] { try Exercise.library + load().customExercises }
    func add(_ exercise: Exercise) throws { try update { $0.customExercises.append(exercise) } }

    func activeSession() throws -> ActiveSession? { try load().active }
    func saveActive(_ active: ActiveSession?) throws { try update { $0.active = active } }

    func preferences() throws -> Preferences { try load().preferences }
    func save(_ preferences: Preferences) throws { try update { $0.preferences = preferences } }

    func startOver() throws {
        guard cache == nil else { throw RepositoryError.stillReadable }
        do {
            // Read once more, so that only a file still damaged at this moment is ever moved.
            cache = try read()
        } catch RepositoryError.unreadable {
            do {
                try FileManager.default.setAside(url) { try write(WorkoutData()) }
            } catch {
                throw RepositoryError.writeFailed
            }
            return
        }
        throw RepositoryError.stillReadable
    }
}

extension FileManager {
    /// Renames a file so that a new one can take its place. The old one is never deleted: if it can't be moved nothing
    /// happens, and if the new one can't be written it is moved back.
    func setAside(_ file: URL, at moment: Date = Date(), begin: () throws -> Void) throws {
        let stamp = moment.formatted(Date.ISO8601FormatStyle(dateSeparator: .omitted, timeSeparator: .omitted))
        let name = "\(file.deletingPathExtension().lastPathComponent)-unreadable-\(stamp).\(file.pathExtension)"
        let kept = file.deletingLastPathComponent().appending(path: name)
        try moveItem(at: file, to: kept)
        do {
            try begin()
        } catch {
            try? moveItem(at: kept, to: file)
            throw error
        }
    }
}
