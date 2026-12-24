import Foundation

/// Keeps finished clouds in a folder of the system's cache, so each is made once in the life of an installed app.
/// The system may empty the folder at any time; a missing cloud is simply made again.
public struct PlateStore: Sendable {
    /// Raise this whenever a cloud's recipe changes, or old pictures would be used for new clouds.
    static let edition = 5
    let folder: URL?

    /// Pass nil to keep nothing on disk.
    public init(folder: URL?) { self.folder = folder }

    public static func standard() -> PlateStore {
        PlateStore(folder: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appending(path: "Clouds", directoryHint: .isDirectory))
    }

    private func file(_ kind: CloudKind, _ evolved: Bool) -> URL? {
        folder?.appending(path: "\(kind.rawValue)-\(evolved ? "b" : "a")-\(Self.edition).cloud")
    }

    func has(_ kind: CloudKind, evolved: Bool) -> Bool {
        file(kind, evolved).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    func load(_ kind: CloudKind, evolved: Bool) -> CloudPlate? {
        guard let file = file(kind, evolved), let packed = try? Data(contentsOf: file),
              let data = try? (packed as NSData).decompressed(using: .lz4) as Data else { return nil }
        return CloudPlate(kind: kind, data: data)
    }

    func save(_ plate: CloudPlate, evolved: Bool) {
        guard let folder, let file = file(plate.kind, evolved), let packed = try? (plate.data as NSData).compressed(using: .lz4) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? (packed as Data).write(to: file, options: .atomic)
        // Clouds made by an older version of the app will never be read again.
        for old in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where !old.lastPathComponent.hasSuffix("-\(Self.edition).cloud") {
            try? FileManager.default.removeItem(at: old)
        }
    }
}

extension CloudPlate {
    /// Width, height and whether there is lightning, then every map end to end.
    var data: Data {
        var d = Data(capacity: 12 + maps.count)
        for v in [UInt32(width), UInt32(height), isLit ? 1 : 0] { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d.append(maps.at, count: maps.count)
        return d
    }

    convenience init?(kind: CloudKind, data: Data) {
        func number(_ i: Int) -> Int { data.dropFirst(i * 4).prefix(4).reversed().reduce(0) { $0 << 8 | Int($1) } }
        guard data.count > 12 else { return nil }
        let w = number(0), h = number(1), lit = number(2) == 1
        guard w > 0, h > 0, w < 4096, h < 4096, data.count == 12 + w * h * Self.planes(isLit: lit) else { return nil }
        let maps: Store<UInt8>? = data.withUnsafeBytes { bytes in bytes.baseAddress.map { Store(copying: $0 + 12, count: bytes.count - 12) } }
        guard let maps else { return nil }
        self.init(kind: kind, width: w, height: h, maps: maps, isLit: lit)
    }
}
