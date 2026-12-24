import Foundation

/// The journal as two JSON files in Application Support.
///
/// A year of daily entries is well under 200 KB, so the whole file is read once, held in memory, and
/// rewritten atomically on change. Drafts are kept apart because they are written on every keystroke.
actor FileJournalRepository: JournalRepository {
    private struct Volume: Codable {
        /// Raise this when the file's shape changes, and convert older files in `openShelf`.
        static let currentVersion = 1

        var version = Volume.currentVersion
        var entries: [Entry]
    }

    private struct VersionStamp: Decodable {
        var version: Int
    }

    private let directory: URL
    private let firstPages: @Sendable () -> [Entry]
    private var shelf: [UUID: Entry]?
    private var drafts: [String: Draft]?
    /// The drafts file is there but damaged. It is left where it is until a new draft needs its place.
    private var areDraftsDamaged = false
    private var broadcaster = ChangeBroadcaster()

    /// - Parameter firstPages: What a brand new journal contains. Return `[]` to ship an empty one.
    init(directory: URL, firstPages: @escaping @Sendable () -> [Entry] = { [] }) {
        self.directory = directory
        self.firstPages = firstPages
    }

    static var defaultDirectory: URL { URL.applicationSupportDirectory.appending(path: "Journal", directoryHint: .isDirectory) }

    private var journalFile: URL { directory.appending(path: "journal.json") }
    private var draftsFile: URL { directory.appending(path: "drafts.json") }

    // MARK: Entries

    func entries() throws -> [Entry] { try openShelf().values.sorted(by: Entry.newestFirst) }

    func save(_ entry: Entry) throws {
        var next = try openShelf()
        next[entry.id] = entry
        try commit(next)
    }

    func delete(id: UUID) throws {
        var next = try openShelf()
        guard next.removeValue(forKey: id) != nil else { throw JournalFailure.missing }
        try commit(next)
    }

    /// If the file exists but can't be decoded this throws and leaves it alone. Treating it as
    /// empty would mean the next save quietly replaced somebody's journal.
    private func openShelf() throws -> [UUID: Entry] {
        if let shelf { return shelf }
        let entries: [Entry]
        if FileManager.default.fileExists(atPath: journalFile.path) {
            entries = try readVolume().entries
        } else {
            entries = firstPages()
            try write(Volume(entries: entries), to: journalFile)
        }
        let opened = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { _, later in later })
        shelf = opened
        return opened
    }

    private func readVolume() throws -> Volume {
        // The version is looked at first and by itself, because a later Vellum may have changed everything else.
        do {
            let stamp: VersionStamp = try read(journalFile)
            if stamp.version > Volume.currentVersion { throw JournalFailure.fromNewerVersion }
        } catch JournalFailure.unreadable {
            // Not even a version. Reading the whole of it says the same.
        }
        return try read(journalFile)
    }

    func startOver() throws {
        guard shelf == nil else { throw JournalFailure.stillReadable }
        do {
            // Read once more, so that only a file still damaged at this moment is ever moved.
            _ = try readVolume()
        } catch JournalFailure.unreadable {
            try replace(journalFile, with: Volume(entries: []))
            shelf = [:]
            broadcaster.send(.entries)
            return
        }
        throw JournalFailure.stillReadable
    }

    /// Memory follows disk, so a failed write never shows the user something that isn't kept.
    private func commit(_ next: [UUID: Entry]) throws {
        try write(Volume(entries: next.values.sorted(by: Entry.newestFirst)), to: journalFile)
        shelf = next
        broadcaster.send(.entries)
    }

    // MARK: Drafts

    func draft(for target: DraftTarget) throws -> Draft? { try openDrafts()[target.key] }

    func saveDraft(_ draft: Draft, for target: DraftTarget) throws {
        var next = try openDrafts()
        next[target.key] = draft
        try commit(next)
    }

    func discardDraft(for target: DraftTarget) throws {
        var next = try openDrafts()
        guard next.removeValue(forKey: target.key) != nil else { return }
        try commit(next)
    }

    /// Damaged drafts count as none, because half-written pages must not keep anyone from the finished ones.
    private func openDrafts() throws -> [String: Draft] {
        if let drafts { return drafts }
        var opened: [String: Draft] = [:]
        if FileManager.default.fileExists(atPath: draftsFile.path) {
            do {
                opened = try read(draftsFile)
            } catch JournalFailure.unreadable {
                areDraftsDamaged = true
            }
        }
        drafts = opened
        return opened
    }

    private func commit(_ next: [String: Draft]) throws {
        if areDraftsDamaged {
            // Drafts carry no version. If the journal is from a later Vellum they are too, and this stops there.
            _ = try openShelf()
            try replace(draftsFile, with: next)
            areDraftsDamaged = false
        } else {
            try write(next, to: draftsFile)
        }
        drafts = next
        broadcaster.send(.drafts)
    }

    // MARK: Changes

    func changes() -> AsyncStream<JournalChange> {
        broadcaster.listen { [weak self] id in Task { await self?.stopListening(id) } }
    }

    private func stopListening(_ id: UUID) { broadcaster.remove(id) }

    // MARK: Files

    private func read<Value: Decodable>(_ file: URL) throws -> Value {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: file) else { throw JournalFailure.unavailable }
        guard let value = try? decoder.decode(Value.self, from: data) else { throw JournalFailure.unreadable }
        return value
    }

    /// For a damaged file: keeps it under another name and writes a new one in its place.
    private func replace(_ file: URL, with value: some Encodable) throws {
        do {
            try FileManager.default.setAside(file) { try write(value, to: file) }
        } catch {
            throw JournalFailure.unwritable
        }
    }

    private func write(_ value: some Encodable, to file: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // A journal is private: encrypted whenever the phone is locked. "Unless open" still lets
            // an autosave that has already begun finish if the screen locks under it.
            try encoder.encode(value).write(to: file, options: [.atomic, .completeFileProtectionUnlessOpen])
        } catch {
            throw JournalFailure.unwritable
        }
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
