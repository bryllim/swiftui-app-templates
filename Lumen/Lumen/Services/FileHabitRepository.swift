import Foundation

/// Keeps the journal in one JSON file. Every change is written atomically before
/// it is reported as done, so memory and disk never disagree.
actor FileHabitRepository: HabitRepository {
    private let url: URL
    private let seed: @Sendable () -> Journal
    private var cached: Journal?
    private var feed = ChangeFeed()

    /// - Parameter seed: Supplies the first journal when no file exists yet.
    init(url: URL, seed: @escaping @Sendable () -> Journal) {
        self.url = url
        self.seed = seed
    }

    static var defaultURL: URL {
        URL.applicationSupportDirectory.appending(path: "Lumen/journal.json")
    }

    func journal() throws -> Journal {
        if let cached { return cached }
        guard FileManager.default.fileExists(atPath: url.path) else {
            let first = seed()
            try write(first)
            cached = first
            return first
        }
        let journal = try read()
        cached = journal
        return journal
    }

    /// Whatever goes wrong, the file is left exactly as it is. Because every change starts
    /// by reading, a file we cannot read is also one we never overwrite.
    private func read() throws -> Journal {
        guard let data = try? Data(contentsOf: url) else { throw RepositoryError.unavailable }
        // Looked at first and by itself, because a later Lumen may have changed everything else.
        if let stamp = try? Self.decoder.decode(VersionStamp.self, from: data), stamp.version > Journal.currentVersion {
            throw RepositoryError.fromNewerVersion
        }
        guard let journal = try? Self.decoder.decode(Journal.self, from: data) else { throw RepositoryError.unreadable }
        return journal
    }

    private struct VersionStamp: Decodable {
        var version: Int
    }

    func add(_ habit: Habit) throws {
        try commit { $0.add(habit) }
    }

    @discardableResult
    func update(_ id: Habit.ID, _ change: @escaping @Sendable (inout Habit) -> Void) throws -> Habit {
        try commit { try $0.update(id, change) }
    }

    func delete(_ id: Habit.ID) throws {
        try commit { try $0.remove(id) }
    }

    func reorder(_ ids: [Habit.ID]) throws {
        try commit { $0.reorder(ids) }
    }

    @discardableResult
    func updateSettings(_ change: @escaping @Sendable (inout LumenSettings) -> Void) throws -> LumenSettings {
        try commit {
            change(&$0.settings)
            return $0.settings
        }
    }

    func replaceHabits(with habits: [Habit]) throws {
        try commit { $0.habits = habits }
    }

    func startOver() throws {
        guard cached == nil else { throw RepositoryError.stillReadable }
        do {
            // Read once more, so that only a file still damaged at this moment is ever moved.
            cached = try read()
        } catch RepositoryError.unreadable {
            let empty = Journal()
            do {
                try FileManager.default.setAside(url) { try write(empty) }
            } catch {
                throw RepositoryError.unwritable
            }
            cached = empty
            feed.send()
            return
        }
        throw RepositoryError.stillReadable
    }

    func changes() -> AsyncStream<Void> {
        feed.subscribe()
    }

    private func commit<Result>(_ change: (inout Journal) throws -> Result) throws -> Result {
        var next = try journal()
        let result = try change(&next)
        try write(next)
        cached = next
        feed.send()
        return result
    }

    private func write(_ journal: Journal) throws {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try Self.encoder.encode(journal).write(to: url, options: .atomic)
        } catch {
            throw RepositoryError.unwritable
        }
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

extension FileManager {
    /// Renames a file so that a new one can take its place. The old one is never deleted: if it can't be
    /// moved nothing happens, and if the new one can't be written it is moved back.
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
