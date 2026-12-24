import Foundation

/// Keeps the library in one JSON file. Every change is written atomically before it is reported as done, so memory
/// and disk never disagree.
actor FileLibraryRepository: LibraryRepository {
    private let url: URL
    private let seed: @Sendable () -> Library
    private var cached: Library?
    private var feed = ChangeFeed()

    /// - Parameter seed: Supplies the first library when no file exists yet.
    init(url: URL, seed: @escaping @Sendable () -> Library) {
        self.url = url
        self.seed = seed
    }

    static var defaultURL: URL { URL.applicationSupportDirectory.appending(path: "Facet/library.json") }

    func library() throws -> Library {
        if let cached { return cached }
        guard FileManager.default.fileExists(atPath: url.path) else {
            let first = seed()
            try write(first)
            cached = first
            return first
        }
        let library = try read()
        cached = library
        return library
    }

    /// Whatever goes wrong, the file is left exactly as it is. Every change starts by reading, so a file that cannot
    /// be read is also one that is never overwritten.
    private func read() throws -> Library {
        guard let data = try? Data(contentsOf: url) else { throw RepositoryError.unavailable }
        // Looked at first and by itself, because a later Facet may have changed everything else.
        if let stamp = try? Self.decoder.decode(VersionStamp.self, from: data), stamp.version > Library.currentVersion {
            throw RepositoryError.fromNewerVersion
        }
        guard let library = try? Self.decoder.decode(Library.self, from: data) else { throw RepositoryError.unreadable }
        return library
    }

    private struct VersionStamp: Decodable {
        var version: Int
    }

    func startOver() throws {
        do {
            // Read once more, so that only a file still damaged at this moment is ever moved.
            _ = try library()
        } catch RepositoryError.unreadable {
            let empty = Library()
            do {
                try FileManager.default.setAside(url) { try write(empty) }
            } catch {
                throw RepositoryError.unwritable
            }
            cached = empty
            feed.send()
            return
        }
        // It opens after all, and the screens that said otherwise should hear of it.
        feed.send()
        throw RepositoryError.stillReadable
    }

    @discardableResult
    func update<Result: Sendable>(_ change: @escaping @Sendable (inout Library) throws -> Result) throws -> Result {
        var next = try library()
        let result = try change(&next)
        try write(next)
        cached = next
        feed.send()
        return result
    }

    func changes() -> AsyncStream<Void> { feed.subscribe() }

    private func write(_ library: Library) throws {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.encoder.encode(library).write(to: url, options: .atomic)
        } catch {
            throw RepositoryError.unwritable
        }
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

extension FileManager {
    /// Renames a file so that a new one can take its place. The old one is never deleted: if it cannot be moved
    /// nothing happens, and if the new one cannot be written it is moved back.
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
