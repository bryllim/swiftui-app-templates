import Foundation

/// How a card asks its question.
enum StudyMode: String, CaseIterable, Codable, Sendable, Identifiable {
    /// See the word, say what it means, then look.
    case recall
    /// See the word and pick its meaning out of four.
    case choose
    /// See the meaning and write the word.
    case type
    /// Hear the word without seeing it.
    case listen

    var id: String { rawValue }
}
