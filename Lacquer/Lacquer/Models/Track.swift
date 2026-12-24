import Bandroom
import Foundation

/// One piece on one side of a record.
struct Track: Identifiable, Sendable, Hashable {
    typealias ID = String

    /// "low-water/2": the album, then where it comes on it.
    var id: ID
    var title: String
    /// The music itself, as instructions for the players. Nothing is recorded until it is needed.
    var piece: Piece

    /// How long it plays, which is known from the score without playing it.
    var seconds: Double { TrackFacts.of(self).seconds }
    /// How loud it is along its length, 0 to 1.
    var loudness: [Double] { TrackFacts.of(self).loudness }
}

/// What a score says about a track. Writing one out takes a few milliseconds and these are asked for constantly, so each is kept.
struct TrackFacts: Sendable {
    var seconds: Double
    var loudness: [Double]

    private static let lock = NSLock()
    nonisolated(unsafe) private static var known: [Track.ID: TrackFacts] = [:]

    static func of(_ track: Track) -> TrackFacts {
        lock.lock()
        defer { lock.unlock() }
        if let facts = known[track.id] { return facts }
        let score = Composer.compose(track.piece)
        let facts = TrackFacts(seconds: score.length, loudness: loudness(score, steps: 40))
        known[track.id] = facts
        return facts
    }

    /// An estimate from the notes: how many are sounding, how firmly, and how recently they were struck.
    private static func loudness(_ score: Score, steps: Int) -> [Double] {
        var levels = [Double](repeating: 0, count: steps)
        let width = score.length / Double(steps)
        for note in score.notes where note.part != .time {
            let first = Int(note.start / width), last = min(Int((note.start + note.length) / width), steps - 1)
            guard first <= last, first >= 0 else { continue }
            for step in first...last {
                let overlap = min(note.start + note.length, Double(step + 1) * width) - max(note.start, Double(step) * width)
                levels[step] += note.force * note.force * max(overlap, 0) * exp(-Double(step - first) * 0.4)
            }
        }
        let top = levels.max() ?? 0
        return levels.map { top > 0 ? ($0 / top).squareRoot() : 0 }
    }
}
