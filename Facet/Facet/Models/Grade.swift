import Foundation

/// How well a card was remembered, in the order the answers are offered.
enum Grade: Int, CaseIterable, Codable, Sendable, Identifiable {
    case again = 1, hard, good, easy

    var id: Int { rawValue }
    /// Everything but "again" counts as having remembered.
    var isRemembered: Bool { self != .again }
}
