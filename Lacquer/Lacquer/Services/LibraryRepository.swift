import Foundation

/// Where records and everything remembered about them come from. Swap this for your own service.
protocol LibraryRepository: Sendable {
    /// Every record on the shelf, in shelf order.
    func albums() async throws -> [Album]
    func library() async throws -> Library
    /// Changes what is remembered and returns the result. Changes are made one after another, never on top of each other.
    @discardableResult
    func update(_ change: @escaping @Sendable (inout Library) -> Void) async throws -> Library
    /// The way out when what was saved is damaged and always will be: puts it aside, keeping it, and begins again with nothing
    /// remembered. Refused whenever what was saved can be read, may be readable later, or belongs to a newer version.
    func startOver() async throws
}

enum LibraryFault: Error {
    /// The file is there and could be opened, but makes no sense.
    case damaged
    /// The phone would not hand the file over just now.
    case unavailable
    case fromNewerVersion
    case unwritable
    /// There is no need to start over.
    case stillReadable
}

/// Keeps the library in one small file.
actor FileLibraryRepository: LibraryRepository {
    private let url: URL
    private let catalogue: [Album]
    private let first: @Sendable () -> Library
    private var known: Library?

    /// `first` is what a brand new library starts with.
    init(url: URL, catalogue: [Album], first: @escaping @Sendable () -> Library) {
        (self.url, self.catalogue, self.first) = (url, catalogue, first)
    }

    static func standard(first: @escaping @Sendable () -> Library) -> FileLibraryRepository {
        FileLibraryRepository(url: URL.applicationSupportDirectory.appending(path: "library.json"), catalogue: Catalogue.albums, first: first)
    }

    func albums() async throws -> [Album] {
        let removed = try read().removed
        // Track lengths come from the scores. Working them out here keeps that off the main thread.
        for album in catalogue { _ = album.seconds }
        return catalogue.filter { !removed.contains($0.id) }
    }

    func library() async throws -> Library { try read() }

    @discardableResult
    func update(_ change: @escaping @Sendable (inout Library) -> Void) async throws -> Library {
        var library = try read()
        change(&library)
        guard library != known else { return library }
        try write(library)
        return library
    }

    private func read() throws -> Library {
        if let known { return known }
        guard FileManager.default.fileExists(atPath: url.path) else {
            let library = first()
            try write(library)
            return library
        }
        let library = try open()
        known = library
        return library
    }

    /// Whatever goes wrong here, the file is left as it is. Every change starts by reading, so a file that can't be read is never written over.
    private func open() throws -> Library {
        guard let data = try? Data(contentsOf: url) else { throw LibraryFault.unavailable }
        // Looked at by itself first, because a later version may have changed everything else.
        if let stamp = try? JSONDecoder().decode(Stamp.self, from: data), stamp.version > Library.currentVersion { throw LibraryFault.fromNewerVersion }
        guard let library = try? JSONDecoder().decode(Library.self, from: data) else { throw LibraryFault.damaged }
        return library
    }

    private struct Stamp: Decodable { var version: Int }

    func startOver() async throws {
        guard known == nil else { throw LibraryFault.stillReadable }
        do {
            // Read once more, so that only a file that is damaged at this very moment is ever moved.
            known = try open()
        } catch LibraryFault.damaged {
            do { try FileManager.default.setAside(url) { try write(Library()) } } catch { throw LibraryFault.unwritable }
            return
        }
        throw LibraryFault.stillReadable
    }

    private func write(_ library: Library) throws {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(library).write(to: url, options: .atomic)
            known = library
        } catch { throw LibraryFault.unwritable }
    }
}

extension FileManager {
    /// Renames a file so that a new one can take its place. The old one is never deleted, and if the new one can't be written it goes back.
    func setAside(_ file: URL, at moment: Date = Date(), begin: () throws -> Void) throws {
        let stamp = moment.formatted(Date.ISO8601FormatStyle(dateSeparator: .omitted, timeSeparator: .omitted))
        let kept = file.deletingLastPathComponent().appending(path: "\(file.deletingPathExtension().lastPathComponent)-damaged-\(stamp).\(file.pathExtension)")
        try moveItem(at: file, to: kept)
        do { try begin() } catch {
            try? moveItem(at: kept, to: file)
            throw error
        }
    }
}

/// Keeps everything in memory, and can be told to be slow or to fail. For previews, tests and launch arguments.
actor MockLibraryRepository: LibraryRepository {
    enum Behaviour: Sendable {
        case normal, stalled
        /// Fails a number of times, then works, so a retry can be seen to work.
        case failing(times: Int)
        /// Fails until it is started over.
        case damaged
    }

    private let catalogue: [Album]
    private var stored: Library
    private var behaviour: Behaviour
    private let canWrite: Bool

    init(_ library: Library = Library(), catalogue: [Album] = Catalogue.albums, behaviour: Behaviour = .normal, canWrite: Bool = true) {
        (stored, self.catalogue, self.behaviour, self.canWrite) = (library, catalogue, behaviour, canWrite)
    }

    func albums() async throws -> [Album] {
        try await answer()
        return catalogue.filter { !stored.removed.contains($0.id) }
    }

    func library() async throws -> Library {
        if case .stalled = behaviour { try await answer() }
        return stored
    }

    @discardableResult
    func update(_ change: @escaping @Sendable (inout Library) -> Void) async throws -> Library {
        guard canWrite else { throw LibraryFault.unwritable }
        if case .damaged = behaviour { throw LibraryFault.damaged }
        change(&stored)
        return stored
    }

    func startOver() async throws {
        guard case .damaged = behaviour else { throw LibraryFault.stillReadable }
        guard canWrite else { throw LibraryFault.unwritable }
        (stored, behaviour) = (Library(), .normal)
    }

    private func answer() async throws {
        switch behaviour {
        case .normal: return
        case .stalled: try await Task.sleep(for: .seconds(3600))
        case .failing(let times):
            guard times > 0 else { return }
            behaviour = .failing(times: times - 1)
            throw LibraryFault.unavailable
        case .damaged: throw LibraryFault.damaged
        }
    }
}
