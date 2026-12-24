import Foundation

/// Everything the app remembers between launches. The records themselves come with the app and are not stored.
struct Library: Sendable, Hashable, Codable {
    /// Raise this when an older app could no longer make sense of the file.
    static let currentVersion = 1

    var version = currentVersion
    var queue = PlayQueue()
    /// The record the queue was started from. For a mix this is the mix, and not the records its tracks came from.
    var onDeck: Album.ID?
    /// How far into the current track, in seconds.
    var position = 0.0
    var speed = Speed.thirtyThree
    /// The record last turned to face you on the shelf.
    var facing: Album.ID?
    /// Records that have been taken off the shelf.
    var removed: Set<Album.ID> = []
    var mixes: [Mix] = []
    var plays: [Play] = []
}

extension Library {
    /// Anything missing from an older file starts as it would in a new one, so adding to this never costs anybody their mixes.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        version = try values.decodeIfPresent(Int.self, forKey: .version) ?? version
        queue = try values.decodeIfPresent(PlayQueue.self, forKey: .queue) ?? queue
        onDeck = try values.decodeIfPresent(Album.ID.self, forKey: .onDeck)
        position = try values.decodeIfPresent(Double.self, forKey: .position) ?? position
        speed = try values.decodeIfPresent(Speed.self, forKey: .speed) ?? speed
        facing = try values.decodeIfPresent(Album.ID.self, forKey: .facing)
        removed = try values.decodeIfPresent(Set<Album.ID>.self, forKey: .removed) ?? removed
        mixes = try values.decodeIfPresent([Mix].self, forKey: .mixes) ?? mixes
        plays = try values.decodeIfPresent([Play].self, forKey: .plays) ?? plays
    }

    /// Adds a listen, or brings one that is still going up to date.
    mutating func log(_ play: Play) {
        if let place = plays.lastIndex(where: { $0.id == play.id }) { plays[place] = play } else { plays.append(play) }
    }
}

/// One listen: which track, when it began and how much of it was heard.
struct Play: Identifiable, Sendable, Hashable, Codable {
    var id: UUID
    var track: Track.ID
    var began: Date
    var seconds: Double
}

/// Counts what is really heard: time with the needle down, not time with a track chosen.
struct PlayLog: Sendable, Hashable {
    /// Anything shorter was somebody looking for something else.
    static let shortest = 8.0

    private var play: Play?
    private var since: Date?

    mutating func needleDown(on track: Track.ID, at now: Date) {
        if play?.track != track { play = Play(id: UUID(), track: track, began: now, seconds: 0) }
        if since == nil { since = now }
    }

    mutating func needleUp(at now: Date) {
        play?.seconds += since.map { max(now.timeIntervalSince($0), 0) } ?? 0
        since = nil
    }

    /// The listen so far, once there is enough of it to count.
    func current(at now: Date) -> Play? {
        guard var play else { return nil }
        play.seconds += since.map { max(now.timeIntervalSince($0), 0) } ?? 0
        return play.seconds >= Self.shortest ? play : nil
    }

    /// The next time the needle comes down is a new listen, even of the same track.
    mutating func close() { (play, since) = (nil, nil) }
}

/// When to stop playing.
enum SleepTimer: Sendable, Hashable {
    case at(Date), endOfTrack, endOfSide
}
