import Foundation

/// Parts of a VoiceOver label read as separate sentences. What people write often has its own full stop, or
/// a question mark, and then it isn't given another.
enum Spoken {
    private static let closers: Set<Character> = ["”", "’", "\"", "'", ")", "»"]
    private static let stops: Set<Character> = [".", "!", "?", "…", "。", "！", "？"]

    static func sentences(_ parts: String?...) -> String {
        parts.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .reduce(into: "") { whole, part in
                if let last = whole.last(where: { !closers.contains($0) }) { whole += stops.contains(last) ? " " : ". " }
                whole += part
            }
    }
}
