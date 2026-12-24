import Foundation

/// A record of your own, made from other records.
struct Mix: Identifiable, Sendable, Hashable, Codable {
    var id: UUID
    var title: String
    var tracks: [Track.ID]
    var made: Date

    static let longestTitle = 40

    /// The same track can be on a mix twice, so a place on it is known by its track and which time it is.
    struct Row: Identifiable, Sendable, Hashable {
        var id: String
        var track: Track.ID
    }

    var rows: [Row] {
        var seen: [Track.ID: Int] = [:]
        return tracks.map { track in
            seen[track, default: 0] += 1
            return Row(id: "\(track) \(seen[track] ?? 0)", track: track)
        }
    }

    /// Moves one to just before another, or to the end.
    mutating func move(_ row: Row.ID, before next: Row.ID?) {
        var rows = rows
        guard row != next, let from = rows.firstIndex(where: { $0.id == row }) else { return }
        let moved = rows.remove(at: from)
        rows.insert(moved, at: next.map { next in rows.firstIndex { $0.id == next } ?? from } ?? rows.count)
        tracks = rows.map(\.track)
    }

    /// How a mix is known on the deck, where it stands among other records.
    var recordID: Album.ID { Self.prefix + id.uuidString }
    private static let prefix = "mix/"
}

extension Album {
    var isMix: Bool { id.hasPrefix("mix/") }
}

/// Every track there is and the record it came from.
struct TrackIndex: Sendable, Hashable {
    struct Entry: Sendable, Hashable {
        var track: Track
        var album: Album
    }

    private var entries: [Track.ID: Entry] = [:]
    /// In shelf order.
    private(set) var albums: [Album] = []

    init(_ albums: [Album] = []) {
        self.albums = albums
        for album in albums {
            for track in album.tracks { entries[track.id] = Entry(track: track, album: album) }
        }
    }

    subscript(_ id: Track.ID) -> Entry? { entries[id] }

    /// Presses a mix as a record, with a colour poured from everything on it. Tracks that no longer exist are left off.
    func press(_ mix: Mix) -> Album {
        let parts = mix.tracks.compactMap { entries[$0] }, whole = parts.reduce(0) { $0 + $1.track.seconds }
        // The sides are filled in order, and the record is turned over as near the middle as the tracks allow.
        var sideA: [Track] = [], time = 0.0
        for part in parts {
            if !sideA.isEmpty, time + part.track.seconds / 2 > whole / 2 { break }
            sideA.append(part.track)
            time += part.track.seconds
        }
        let seed = mix.id.uuidString.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        let colour = Colourway.mixing(parts.map { (colour: $0.album.pressing, weight: $0.track.seconds) }, seed: seed)
        return Album(id: mix.recordID, title: mix.title, artist: Self.sources(parts.map(\.album)), year: Calendar.current.component(.year, from: mix.made),
                     notes: "Pressed on \(mix.made.formatted(.dateTime.day().month(.wide).year())).",
                     pressing: colour ?? .clear, label: LabelDesign(motif: .cues, paper: .white),
                     sideA: sideA, sideB: Array(parts.map(\.track).dropFirst(sideA.count)))
    }

    /// "Low Water and Two Rivers", or "Low Water and 3 more".
    private static func sources(_ albums: [Album]) -> String {
        var names: [String] = []
        for album in albums where !names.contains(album.title) { names.append(album.title) }
        return switch names.count {
        case 0: "Nothing on it yet"
        case 1: names[0]
        case 2: "\(names[0]) and \(names[1])"
        default: "\(names[0]) and \(names.count - 1) more"
        }
    }
}

extension Colourway {
    /// Pours several colours into one mould. Each counts by how long it plays, and they mix as filters do,
    /// so red and blue make a deep violet and anything with clear only gets lighter.
    static func mixing(_ parts: [(colour: Colourway, weight: Double)], seed: Int) -> Colourway? {
        let total = parts.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return nil }
        func mean(_ value: (Colourway) -> Double) -> Double { parts.reduce(0) { $0 + value($1.colour) * $1.weight } / total }
        func channel(_ value: (Tint) -> Double) -> Double {
            exp(mean { colour in
                let first = log(max(value(colour.tint), 0.002))
                return colour.second.map { (first + log(max(value($0), 0.002))) / 2 } ?? first
            })
        }
        // Mixing pigments darkens. A little is given back so that a mix of many still lets light through.
        let distinct = Set(parts.map(\.colour.name)).count, lift = min(Double(distinct - 1) * 0.10, 0.35)
        func brighten(_ x: Double) -> Double { pow(x, 1 - lift) }
        let poured = [channel(\.red), channel(\.green), channel(\.blue)].map(brighten)
        // It also greys. The hue is right by now, so it is made as strong as the colours that went in.
        let top = poured.max() ?? 1, weakest = min((poured.min() ?? 1) / top, 0.98), wanted = min(mean { $0.tint.greyness }, weakest)
        let strength = min(log(max(wanted, 0.01)) / log(weakest), 3.2), rich = poured.map { top * pow($0 / top, strength) }
        return Colourway(name: "Mixed", tint: Tint(rich[0], rich[1], rich[2]), body: mean(\.body), seed: seed)
    }
}
