import Foundation

/// The part of a page worth showing in a list of results: around the first match, cut only between words.
struct Excerpt: Equatable, Sendable {
    let text: String
    let matches: [Range<String.Index>]

    private static let before = 36
    private static let room = 130

    init(_ page: String, matches: [Range<String.Index>]) {
        let matches = matches.sorted { $0.lowerBound < $1.lowerBound }
        var start = page.startIndex
        if let first = matches.first, page.distance(from: page.startIndex, to: first.lowerBound) > Self.before * 2 {
            let near = page.index(first.lowerBound, offsetBy: -Self.before)
            start = page[near..<first.lowerBound].firstIndex(where: \.isWhitespace).map { page.index(after: $0) } ?? first.lowerBound
        }
        var end = page.index(start, offsetBy: Self.room, limitedBy: page.endIndex) ?? page.endIndex
        if end < page.endIndex {
            // Never short of the first match, however long the word it's in.
            let least = matches.first?.upperBound ?? start
            let space = page[start..<end].lastIndex(where: \.isWhitespace) ?? end
            end = max(space, least)
        }
        let opening = start > page.startIndex ? "…" : ""
        let body = end < page.endIndex ? Self.closed(page[start..<end]) : String(page[start..<end])
        let text = opening + body.replacingOccurrences(of: "\n", with: " ")
        self.text = text
        self.matches = matches.compactMap { match in
            guard match.lowerBound >= start, match.upperBound <= end else { return nil }
            let low = opening.count + page.distance(from: start, to: match.lowerBound)
            let high = low + page.distance(from: match.lowerBound, to: match.upperBound)
            guard high <= text.count else { return nil }
            return text.index(text.startIndex, offsetBy: low)..<text.index(text.startIndex, offsetBy: high)
        }
    }

    /// Ends in an ellipsis, without a comma or a full stop left hanging in front of it.
    static func closed(_ words: some StringProtocol) -> String {
        var words = String(words)
        while let last = words.last, last.isWhitespace || last.isPunctuation { words.removeLast() }
        return words + "…"
    }
}
