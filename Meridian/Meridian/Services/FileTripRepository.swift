import Foundation

/// Keeps the logbook in one JSON file. Every change is on disk before it is reported as done, so memory and
/// disk never disagree.
actor FileTripRepository: TripRepository {
    private let url: URL
    private let seed: @Sendable () -> Logbook
    private var cached: Logbook?
    private var feed = ChangeFeed()

    /// - Parameter seed: Supplies the first logbook when no file exists yet.
    init(url: URL, seed: @escaping @Sendable () -> Logbook) {
        (self.url, self.seed) = (url, seed)
    }

    static var defaultURL: URL { URL.applicationSupportDirectory.appending(path: "Meridian/logbook.json") }

    func logbook() throws -> Logbook {
        if let cached { return cached }
        guard FileManager.default.fileExists(atPath: url.path) else {
            let first = seed()
            try write(first)
            cached = first
            return first
        }
        // The file is left as it is. Every change starts by reading, so a file that cannot be read is also one
        // that is never overwritten.
        guard let data = try? Data(contentsOf: url) else { throw RepositoryError.unavailable }
        // Written by a newer version: saving over it could lose what this one cannot see.
        guard let logbook = try? JSONDecoder.logbook.decode(Logbook.self, from: data), logbook.version <= Logbook.currentVersion else {
            throw RepositoryError.unreadable
        }
        cached = logbook
        return logbook
    }

    func startOver() throws {
        do {
            _ = try logbook()
            throw RepositoryError.readable
        } catch RepositoryError.unreadable {
            let aside = asideURL(), next = Logbook()
            do { try FileManager.default.moveItem(at: url, to: aside) } catch { throw RepositoryError.unwritable }
            do { try write(next) } catch {
                // Better an error that says why than a new start nobody saw happen.
                try? FileManager.default.moveItem(at: aside, to: url)
                throw error
            }
            cached = next
            feed.send()
        }
    }

    /// Beside the logbook, named for the moment. Never a name that is taken, so nothing set aside is replaced.
    private func asideURL() -> URL {
        let stamp = Date().formatted(.iso8601.dateSeparator(.dash).timeSeparator(.omitted)), folder = url.deletingLastPathComponent()
        let names = sequence(first: 1) { $0 + 1 }.lazy.map { "logbook-unreadable-\(stamp)\($0 == 1 ? "" : "-\($0)").json" }
        let free = names.first { !FileManager.default.fileExists(atPath: folder.appending(path: $0).path) }
        return folder.appending(path: free ?? "logbook-unreadable-\(UUID().uuidString).json")
    }

    func add(_ trip: Trip) throws { try commit { $0.trips.append(trip) } }

    @discardableResult
    func update(_ id: Trip.ID, _ change: @escaping @Sendable (inout Trip) -> Void) throws -> Trip {
        try commit { try $0.update(id, change) }
    }

    func delete(_ id: Trip.ID) throws { try commit { try $0.remove(id) } }

    @discardableResult
    func updateSettings(_ change: @escaping @Sendable (inout Settings) -> Void) throws -> Settings {
        try commit {
            change(&$0.settings)
            return $0.settings
        }
    }

    func changes() -> AsyncStream<Void> { feed.subscribe() }

    private func commit<Result>(_ change: (inout Logbook) throws -> Result) throws -> Result {
        var next = try logbook()
        let result = try change(&next)
        try write(next)
        cached = next
        feed.send()
        return result
    }

    private func write(_ logbook: Logbook) throws {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder.logbook.encode(logbook).write(to: url, options: .atomic)
        } catch {
            throw RepositoryError.unwritable
        }
    }
}

extension JSONEncoder {
    static var logbook: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

extension JSONDecoder {
    static var logbook: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
