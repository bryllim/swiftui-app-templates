import Foundation

/// When in the day a habit belongs. It sets the temperature of the habit's light,
/// the way daylight itself goes from cool to warm.
enum DayPart: String, CaseIterable, Codable, Sendable, Identifiable {
    case morning, midday, afternoon, evening

    var id: String { rawValue }

    var name: String {
        switch self {
        case .morning: "Morning"
        case .midday: "Midday"
        case .afternoon: "Afternoon"
        case .evening: "Evening"
        }
    }

    /// 0 is cool white, 1 is amber.
    var warmth: Double {
        switch self {
        case .morning: 0
        case .midday: 0.32
        case .afternoon: 0.66
        case .evening: 1
        }
    }
}

/// How much of something makes a day count: eight glasses, twenty minutes.
struct Goal: Hashable, Codable, Sendable {
    static let range = 2...60

    var amount: Int
    /// Plural, as in "8 glasses".
    var unit: String

    init(amount: Int, unit: String) {
        self.amount = min(max(amount, Self.range.lowerBound), Self.range.upperBound)
        self.unit = unit
    }
}
