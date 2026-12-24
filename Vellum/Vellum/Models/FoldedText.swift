import Foundation

/// Text flattened for searching, with a way back to the original.
///
/// Typing "cafe" should find "café" and "strasse" should find "Straße". Foundation's folding covers
/// combining accents; the letters below have no decomposition, so they are spelled out by hand.
struct FoldedText: Sendable {
    let original: String
    private let folded: [Character]
    /// For each folded character, the index in `original` of the letter it came from.
    private let origins: [String.Index]

    init(_ text: String) {
        var folded: [Character] = []
        var origins: [String.Index] = []
        for index in text.indices {
            for character in Self.fold(text[index]) {
                folded.append(character)
                origins.append(index)
            }
        }
        original = text
        self.folded = folded
        self.origins = origins
    }

    static func key(_ text: String) -> String { String(text.flatMap(fold)) }

    func contains(_ needle: [Character]) -> Bool { firstMatch(of: needle, from: 0) != nil }

    /// Every match, as ranges of whole letters in the original text.
    func ranges(of needle: [Character]) -> [Range<String.Index>] {
        var found: [Range<String.Index>] = []
        var position = 0
        while let start = firstMatch(of: needle, from: position) {
            let last = origins[start + needle.count - 1]
            found.append(origins[start]..<original.index(after: last))
            position = start + needle.count
        }
        return found
    }

    private func firstMatch(of needle: [Character], from start: Int) -> Int? {
        guard !needle.isEmpty, folded.count - start >= needle.count else { return nil }
        return (start...(folded.count - needle.count)).first { offset in
            needle.indices.allSatisfy { folded[offset + $0] == needle[$0] }
        }
    }

    private static func fold(_ character: Character) -> [Character] {
        // A fixed locale: in Turkish, lowercasing "I" would otherwise give a letter nobody typed.
        let base = String(character).folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        )
        return base.flatMap { spelledOut[$0].map(Array.init) ?? [$0] }
    }

    private static let spelledOut: [Character: String] = [
        "ø": "o", "ł": "l", "đ": "d", "ð": "d", "ı": "i", "ħ": "h",
        "ß": "ss", "æ": "ae", "œ": "oe", "þ": "th", "’": "'", "‘": "'"
    ]
}

/// What a search is narrowed to. Words must all be present, in the text or as a tag.
struct PageFilter: Equatable, Sendable {
    var query = ""
    var moods: Set<Mood> = []
    var tag: String?

    var isActive: Bool { !words.isEmpty || !moods.isEmpty || tag != nil }

    var words: [[Character]] {
        query.split(whereSeparator: \.isWhitespace)
            .map { Array(FoldedText.key(String($0))) }
            .filter { !$0.isEmpty }
    }

    func admits(_ entry: Entry, folded: FoldedText) -> Bool {
        if !moods.isEmpty, !moods.contains(entry.mood) { return false }
        if let tag, !entry.tags.contains(tag) { return false }
        return words.allSatisfy { word in
            folded.contains(word) || entry.tags.contains { FoldedText($0).contains(word) }
        }
    }
}
