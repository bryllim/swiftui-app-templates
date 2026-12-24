import Foundation

/// What a draft belongs to: the next new page, or an edit of an existing one.
enum DraftTarget: Hashable, Sendable {
    case newPage
    case entry(UUID)

    var key: String {
        switch self {
        case .newPage: "new"
        case .entry(let id): id.uuidString
        }
    }
}

/// Unfinished writing. Saved on every change, so it outlives the app being killed mid-sentence.
struct Draft: Codable, Equatable, Sendable {
    /// Becomes the entry's id, so keeping a page twice can only ever make one entry.
    var id = UUID()
    var text = ""
    var mood: Mood?
    var tags: [String] = []
    var prompt: String?

    init(id: UUID = UUID(), text: String = "", mood: Mood? = nil, tags: [String] = [], prompt: String? = nil) {
        self.id = id
        self.text = text
        self.mood = mood
        self.tags = tags
        self.prompt = prompt
    }

    init(_ entry: Entry) {
        self.init(id: entry.id, text: entry.text, mood: entry.mood, tags: entry.tags, prompt: entry.prompt)
    }

    /// A prompt alone is not writing, so it does not count as something to keep.
    var isBlank: Bool { trimmedText.isEmpty && mood == nil && tags.isEmpty }

    var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var room: PageRoom { PageRoom(text: text) }

    var canBeKept: Bool { !trimmedText.isEmpty && mood != nil && !room.isOverfull }
}
