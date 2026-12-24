/// Who plays.
public enum Voice: String, Sendable, Hashable, Codable, CaseIterable {
    /// Soft electric piano.
    case tines
    /// Upright piano with felt over the strings.
    case felt
    /// Nylon string, plucked.
    case nylon
    /// Vibraphone with soft mallets.
    case mallet
    case pad, bass
    case brushSweep, brushTap, hat, thump
}

/// One note, in seconds.
public struct Note: Sendable, Hashable {
    public var voice: Voice
    public var start: Double
    public var length: Double
    /// As MIDI numbers it: middle C is 60.
    public var pitch: Int
    /// How firmly it is played, 0 to 1.
    public var force: Double
    /// Which part of the arrangement it belongs to.
    public var part: Part

    public enum Part: Sendable, Hashable { case melody, chords, bass, pad, time }
}

/// A finished score, ready to be played.
public struct Score: Sendable, Hashable {
    public var notes: [Note]
    /// In seconds, with room for the last chord to die away.
    public var length: Double
    /// When each chord begins, in order.
    public var chords: [(start: Double, chord: Chord)]
    /// When each bar begins.
    public var bars: [Double]

    public static func == (a: Score, b: Score) -> Bool { a.notes == b.notes && a.length == b.length && a.bars == b.bars }
    public func hash(into hasher: inout Hasher) { hasher.combine(notes); hasher.combine(length) }

    public func chord(at time: Double) -> Chord? { chords.last { $0.start <= time + 0.001 }?.chord }
}

/// What a composer needs to be told. Everything else follows from rules and the seed.
public struct Piece: Sendable, Hashable, Codable {
    public enum Section: String, Sendable, Hashable, Codable { case intro, head, bridge, solo, outro }

    /// How the chords are played.
    public enum Feel: String, Sendable, Hashable, Codable {
        /// Struck and left to ring.
        case held
        /// Taken one note at a time, up and back.
        case broken
        /// Leaning on the offbeats.
        case leaning
        /// Bass, then two light chords.
        case waltz
    }

    public enum Time: String, Sendable, Hashable, Codable { case none, brushes, pulse }

    public var seed: UInt64
    public var key: Key
    /// Beats a minute.
    public var tempo: Double
    public var beats: Int
    /// How late the second half of each beat is, 0 for straight.
    public var swing: Double
    /// One entry for each bar. Two chords share a bar when separated by a space.
    public var head: [String]
    public var bridge: [String]
    /// Two bars each, as "degree:beats". `'` is an octave up, `,` an octave down, `-` a rest.
    public var motif: String
    public var answer: String
    public var form: [Section]
    public var lead: Voice
    public var chords: Voice
    public var feel: Feel
    public var time: Time
    public var hasPad: Bool

    public init(seed: UInt64, key: Key, tempo: Double, beats: Int = 4, swing: Double = 0, head: [String], bridge: [String],
                motif: String, answer: String, form: [Section] = [.intro, .head, .head, .bridge, .head, .outro],
                lead: Voice, chords: Voice, feel: Feel, time: Time, hasPad: Bool) {
        (self.seed, self.key, self.tempo, self.beats, self.swing) = (seed, key, tempo, beats, swing)
        (self.head, self.bridge, self.motif, self.answer, self.form) = (head, bridge, motif, answer, form)
        (self.lead, self.chords, self.feel, self.time, self.hasPad) = (lead, chords, feel, time, hasPad)
    }
}
