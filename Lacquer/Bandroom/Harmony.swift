/// A key: where home is, and which seven notes belong to it.
public struct Key: Sendable, Hashable, Codable {
    public enum Mode: String, Sendable, Hashable, Codable { case major, minor, dorian, lydian, mixolydian }

    public var root: Int
    public var mode: Mode

    /// `root` is a pitch class: C is 0, C sharp 1, and so on to B, 11.
    public init(_ root: Int, _ mode: Mode) { (self.root, self.mode) = (root, mode) }

    public var steps: [Int] {
        switch mode {
        case .major: [0, 2, 4, 5, 7, 9, 11]
        case .minor: [0, 2, 3, 5, 7, 8, 10]
        case .dorian: [0, 2, 3, 5, 7, 9, 10]
        case .lydian: [0, 2, 4, 6, 7, 9, 11]
        case .mixolydian: [0, 2, 4, 5, 7, 9, 10]
        }
    }

    public var notes: [Int] { steps.map { ($0 + root) % 12 } }
}

/// A chord read from its usual symbol, such as "Dm9", "G13" or "C/E".
public struct Chord: Sendable, Hashable {
    public let symbol: String
    public let root: Int
    /// The lowest note, which is the root unless the symbol has a slash.
    public let bass: Int
    /// Distances above the root, most telling first: third, seventh, then colour.
    public let tones: [Int]

    public init?(_ symbol: String) {
        let parts = symbol.split(separator: "/", maxSplits: 1).map(String.init)
        // "6/9" is a chord, not a bass note.
        let hasBass = parts.count == 2 && parts[1].first?.isLetter == true
        let name = hasBass ? parts[0] : symbol
        guard let (root, rest) = Self.note(name), let tones = Self.qualities[rest] else { return nil }
        (self.symbol, self.root, self.tones) = (symbol, root, tones)
        bass = hasBass ? Self.note(parts[1])?.0 ?? root : root
    }

    /// Every note of the chord as pitch classes, bass included.
    public var notes: Set<Int> { Set(tones.map { ($0 + root) % 12 } + [root, bass]) }

    /// The seven notes to play over this chord in this key. A chord note from outside the key pushes out its neighbour.
    public func scale(in key: Key) -> [Int] {
        var scale = Set(key.notes)
        for note in notes where !scale.contains(note) {
            for neighbour in [(note + 1) % 12, (note + 11) % 12] where scale.contains(neighbour) && !notes.contains(neighbour) {
                scale.remove(neighbour)
            }
            scale.insert(note)
        }
        return scale.sorted()
    }

    private static let letters: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]

    private static func note(_ text: String) -> (Int, String)? {
        guard let first = text.first, var pitch = letters[first] else { return nil }
        var rest = text.dropFirst()
        if rest.first == "#" { (pitch, rest) = (pitch + 1, rest.dropFirst()) }
        else if rest.first == "b" { (pitch, rest) = (pitch + 11, rest.dropFirst()) }
        return (pitch % 12, String(rest))
    }

    private static let qualities: [String: [Int]] = [
        "": [4, 7, 0], "m": [3, 7, 0], "6": [4, 9, 7], "m6": [3, 9, 7], "6/9": [4, 9, 2, 7],
        "7": [4, 10, 7], "9": [4, 10, 2, 7], "13": [4, 10, 9, 2], "7sus": [5, 10, 7, 0], "9sus": [5, 10, 2, 7], "sus": [5, 7, 0],
        "7b9": [4, 10, 1, 7], "7b13": [4, 10, 8, 0], "maj7": [4, 11, 7], "maj9": [4, 11, 2, 7], "add9": [4, 2, 7, 0],
        "m7": [3, 10, 7], "m9": [3, 10, 2, 7], "m11": [3, 10, 5, 2], "madd9": [3, 2, 7, 0], "maj7#11": [4, 11, 6, 7],
        "m7b5": [3, 10, 6, 0], "dim7": [3, 9, 6, 0], "mmaj7": [3, 11, 7, 2]
    ]
}
