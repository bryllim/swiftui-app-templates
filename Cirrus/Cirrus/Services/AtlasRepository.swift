import Foundation

enum RepositoryError: Error, Sendable {
    /// The file is there and can be read, but what is in it makes no sense. Trying again will not help.
    case unreadable
    /// The phone would not hand the file over just now.
    case unavailable
    case fromNewerVersion
    case unwritable
    /// Starting over was refused, because the file opens after all.
    case stillReadable
}

/// Keeps the followed places, and the last weather seen for each so there is something to show without a connection.
protocol AtlasRepository: Sendable {
    func atlas() async throws -> Atlas
    @discardableResult func update(_ change: @escaping @Sendable (inout Atlas) -> Void) async throws -> Atlas
    /// Begins again with no places when, and only when, the saved file is damaged. The damaged file is kept.
    func startOver() async throws
    func lastForecast(for id: Place.ID) async -> Forecast?
    func keep(_ forecast: Forecast) async
}

/// The atlas in one JSON file, with a folder of forecasts beside it that can be lost without harm.
actor FileAtlasRepository: AtlasRepository {
    private let folder: URL
    private let first: @Sendable () -> Atlas
    private var cached: Atlas?

    /// - Parameter first: Supplies the atlas when no file exists yet.
    init(folder: URL, first: @escaping @Sendable () -> Atlas) {
        self.folder = folder
        self.first = first
    }

    static var defaultFolder: URL { URL.applicationSupportDirectory.appending(path: "Cirrus", directoryHint: .isDirectory) }

    private var file: URL { folder.appending(path: "atlas.json") }

    func atlas() throws -> Atlas {
        if let cached { return cached }
        guard FileManager.default.fileExists(atPath: file.path) else {
            let atlas = first()
            try write(atlas)
            return atlas
        }
        let atlas = try read()
        cached = atlas
        return atlas
    }

    /// Whatever goes wrong, the file is left as it is. Every change starts by reading, so one that cannot be read is
    /// never written over.
    private func read() throws -> Atlas {
        guard let data = try? Data(contentsOf: file) else { throw RepositoryError.unavailable }
        // Looked at by itself first, because a later version may have changed everything else.
        if let stamp = try? JSONDecoder().decode(Stamp.self, from: data), stamp.version > Atlas.currentVersion { throw RepositoryError.fromNewerVersion }
        guard let atlas = try? JSONDecoder().decode(Atlas.self, from: data) else { throw RepositoryError.unreadable }
        return atlas
    }

    private struct Stamp: Decodable { var version: Int }

    func startOver() throws {
        guard cached == nil else { throw RepositoryError.stillReadable }
        do {
            // Read once more, so that only a file still damaged at this moment is ever moved.
            cached = try read()
        } catch RepositoryError.unreadable {
            do {
                try FileManager.default.setAside(file) { try write(Atlas()) }
            } catch {
                throw RepositoryError.unwritable
            }
            return
        }
        throw RepositoryError.stillReadable
    }

    @discardableResult
    func update(_ change: @escaping @Sendable (inout Atlas) -> Void) throws -> Atlas {
        var next = try atlas()
        change(&next)
        try write(next)
        return next
    }

    func lastForecast(for id: Place.ID) -> Forecast? {
        (try? Data(contentsOf: forecastFile(id))).flatMap { try? JSONDecoder().decode(Forecast.self, from: $0) }
    }

    func keep(_ forecast: Forecast) {
        // Only ever a copy of something that can be fetched again, so a full disk is not worth an alert.
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(forecast).write(to: forecastFile(forecast.place.id), options: .atomic)
    }

    private func forecastFile(_ id: Place.ID) -> URL { folder.appending(path: "forecast-\(id).json") }

    private func write(_ atlas: Atlas) throws {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(atlas).write(to: file, options: .atomic)
            cached = atlas
        } catch {
            throw RepositoryError.unwritable
        }
    }
}

extension FileManager {
    /// Renames a file so that a new one can take its place. The old one is never deleted: if it cannot be moved nothing
    /// happens, and if the new one cannot be written it is moved back.
    func setAside(_ file: URL, at moment: Date = Date(), begin: () throws -> Void) throws {
        let stamp = moment.formatted(Date.ISO8601FormatStyle(dateSeparator: .omitted, timeSeparator: .omitted))
        let kept = file.deletingLastPathComponent().appending(path: "\(file.deletingPathExtension().lastPathComponent)-unreadable-\(stamp).\(file.pathExtension)")
        try moveItem(at: file, to: kept)
        do {
            try begin()
        } catch {
            try? moveItem(at: kept, to: file)
            throw error
        }
    }
}
