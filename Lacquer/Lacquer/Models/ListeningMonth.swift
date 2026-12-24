import Foundation

/// The last thirty days as a stack of records, each as thick as the time spent on it.
struct ListeningMonth: Sendable, Hashable {
    struct Disc: Identifiable, Sendable, Hashable {
        var album: Album
        var seconds: Double
        /// How many tracks from it were heard.
        var plays: Int
        var id: Album.ID { album.id }
    }

    static let days = 30

    /// Most played first.
    var discs: [Disc]
    var seconds: Double { discs.reduce(0) { $0 + $1.seconds } }

    init(_ plays: [Play], until now: Date, index: TrackIndex) {
        let start = now.addingTimeInterval(-Double(Self.days) * 86_400)
        var found: [Album.ID: Disc] = [:]
        for play in plays where play.began > start && play.began <= now {
            // A track heard on a mix still counts for the record it came from.
            guard let album = index[play.track]?.album else { continue }
            found[album.id, default: Disc(album: album, seconds: 0, plays: 0)].seconds += play.seconds
            found[album.id]?.plays += 1
        }
        discs = found.values.sorted { $0.seconds == $1.seconds ? $0.album.title < $1.album.title : $0.seconds > $1.seconds }
    }
}
