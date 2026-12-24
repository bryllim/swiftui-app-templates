import Bandroom

/// What stays the same from one track of an album to the next.
struct Band {
    var album: Album.ID
    var lead: Voice
    var chords: Voice
    var feel: Piece.Feel
    var time: Piece.Time = .brushes
    var hasPad = true

    static let short: [Piece.Section] = [.intro, .head, .bridge, .head, .outro]
    static let usual: [Piece.Section] = [.intro, .head, .head, .bridge, .head, .outro]
    static let long: [Piece.Section] = [.intro, .head, .head, .bridge, .solo, .head, .outro]

    func track(_ number: Int, _ title: String, key: Key, tempo: Double, beats: Int = 4, swing: Double = 0, head: String, bridge: String,
               motif: String, answer: String, form: [Piece.Section] = usual, lead: Voice? = nil, chords: Voice? = nil,
               feel: Piece.Feel? = nil, time: Piece.Time? = nil, hasPad: Bool? = nil) -> Track {
        // The seed comes from the album and the number, so adding an album never changes another.
        let seed = album.unicodeScalars.reduce(UInt64(number)) { $0 &* 131 &+ UInt64($1.value) }
        return Track(id: "\(album)/\(number)", title: title,
                     piece: Piece(seed: seed, key: key, tempo: tempo, beats: beats, swing: swing, head: bars(head), bridge: bars(bridge),
                                  motif: motif, answer: answer, form: form, lead: lead ?? self.lead, chords: chords ?? self.chords,
                                  feel: feel ?? self.feel, time: time ?? self.time, hasPad: hasPad ?? self.hasPad))
    }

    /// "Dm9 | G13 Cmaj9": one entry for each bar.
    private func bars(_ text: String) -> [String] { text.split(separator: "|").map { $0.split(separator: " ").joined(separator: " ") } }
}
