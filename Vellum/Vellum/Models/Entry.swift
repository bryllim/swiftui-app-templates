import Foundation

/// One small page of the journal.
struct Entry: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var text: String
    var mood: Mood
    var tags: [String]
    /// The question on the page when this was written, if it was answering one.
    var prompt: String?
    let createdAt: Date
    /// The day it was where the writer was. See `LocalDay` for why this is stored, not computed.
    let day: LocalDay
    /// Where the writer was, so the clock time can be shown as they saw it.
    let timeZoneID: String
    var editedAt: Date?

    init(
        id: UUID = UUID(), text: String, mood: Mood, tags: [String] = [], prompt: String? = nil,
        createdAt: Date, timeZone: TimeZone, editedAt: Date? = nil
    ) {
        self.id = id
        self.text = text
        self.mood = mood
        self.tags = tags
        self.prompt = prompt
        self.createdAt = createdAt
        self.day = LocalDay(createdAt, in: timeZone)
        self.timeZoneID = timeZone.identifier
        self.editedAt = editedAt
    }

    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .gmt }

    /// Newest first. Falls back to the id so two entries in the same second keep a fixed order.
    static func newestFirst(_ lhs: Entry, _ rhs: Entry) -> Bool {
        if lhs.day != rhs.day { return lhs.day > rhs.day }
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
        return lhs.id.uuidString > rhs.id.uuidString
    }
}

/// Tags are single short words, compared without regard to case or accents.
enum TagName {
    static let longest = 18

    /// Returns nil when nothing usable is left after cleaning.
    static func clean(_ raw: String) -> String? {
        let word = raw
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "#,.")))
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .lowercased()
        return word.isEmpty ? nil : String(word.prefix(longest))
    }

    static func add(_ raw: String, to tags: [String]) -> [String] {
        guard let tag = clean(raw), !tags.contains(where: { FoldedText.key($0) == FoldedText.key(tag) }) else {
            return tags
        }
        return tags + [tag]
    }

    /// Every tag in the journal, most used first, then alphabetical.
    static func ranked(in entries: [Entry]) -> [String] {
        let counts = entries.flatMap(\.tags).reduce(into: [String: Int]()) { $0[$1, default: 0] += 1 }
        return counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
    }
}
