import Foundation

/// Keeps the garden in one JSON file. Every change is written atomically before it is reported
/// as done, so memory and disk never disagree.
actor FileGardenRepository: GardenRepository {
    private let url: URL
    private let seed: @Sendable () -> Garden
    private var cached: Garden?
    private var feed = ChangeFeed()

    /// - Parameter seed: Supplies the first garden when no file exists yet.
    init(url: URL, seed: @escaping @Sendable () -> Garden) {
        self.url = url
        self.seed = seed
    }

    static var defaultURL: URL {
        URL.applicationSupportDirectory.appending(path: "Basalt/garden.json")
    }

    func garden() throws -> Garden {
        if let cached { return cached }
        guard FileManager.default.fileExists(atPath: url.path) else {
            let first = seed()
            try write(first)
            cached = first
            return first
        }
        let garden = try read()
        cached = garden
        return garden
    }

    /// Whatever goes wrong, the file is left exactly as it is. Because every change starts by reading, a file
    /// that cannot be read is also one that is never overwritten.
    private func read() throws -> Garden {
        guard let data = try? Data(contentsOf: url) else { throw RepositoryError.unavailable }
        // Looked at first and by itself, because a later Basalt may have changed everything else.
        if let stamp = try? Self.decoder.decode(VersionStamp.self, from: data), stamp.version > Garden.currentVersion {
            throw RepositoryError.fromNewerVersion
        }
        guard let garden = try? Self.decoder.decode(Garden.self, from: data) else { throw RepositoryError.unreadable }
        return garden
    }

    private struct VersionStamp: Decodable {
        var version: Int
    }

    @discardableResult
    func update<Result: Sendable>(_ change: @escaping @Sendable (inout Garden) -> Result) throws -> Result {
        var next = try garden()
        let result = change(&next)
        try write(next)
        cached = next
        feed.send()
        return result
    }

    func startOver() throws {
        if cached == nil {
            do {
                // Read once more, so that only a file still damaged at this moment is ever moved.
                cached = try read()
            } catch RepositoryError.unreadable {
                let empty = Garden()
                do {
                    try FileManager.default.setAside(url) { try write(empty) }
                } catch {
                    throw RepositoryError.unwritable
                }
                cached = empty
                feed.send()
                return
            }
        }
        // It opens after all, so whoever still shows an error should look again.
        feed.send()
        throw RepositoryError.stillReadable
    }

    func changes() -> AsyncStream<Void> { feed.subscribe() }

    private func write(_ garden: Garden) throws {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.encoder.encode(garden).write(to: url, options: .atomic)
        } catch {
            throw RepositoryError.unwritable
        }
    }

    // Dates are kept to the fraction of a second: a session that is one second short is not a full one.
    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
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
