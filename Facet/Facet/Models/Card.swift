import Foundation

struct Card: Identifiable, Hashable, Codable, Sendable {
    /// Where a card is in its life.
    enum Stage: Hashable, Codable, Sendable {
        case new
        /// Being learned for the first time, minutes apart. `step` counts from zero.
        case learning(step: Int, due: Date)
        /// Known well enough to wait whole days.
        case review(due: Day)
        /// Forgotten, and back to minutes until it is remembered again.
        case relearning(step: Int, due: Date)
    }

    let id: UUID
    var front: String
    var back: String
    var example: String?
    var exampleMeaning: String?
    /// Anything worth knowing that is not the answer.
    var note: String?

    var stage = Stage.new
    var memory: Memory?
    var lastAnswered: Day?
    var answers = 0
    var lapses = 0

    init(id: UUID = UUID(), front: String, back: String, example: String? = nil,
         exampleMeaning: String? = nil, note: String? = nil) {
        (self.id, self.front, self.back) = (id, front, back)
        (self.example, self.exampleMeaning, self.note) = (example, exampleMeaning, note)
    }

    var isNew: Bool { stage == .new }

    /// A word is known when it can be left alone for three weeks. This is what earns a facet, and it can be lost.
    var isKnown: Bool {
        guard case .review = stage, let memory else { return false }
        return memory.stability >= Self.knownStability
    }

    static let knownStability = 21.0

    /// Whether the card should be shown on `today`. Cards in the middle of learning count from the day they fall on.
    func isDue(on today: Day, clock: DayClock) -> Bool {
        switch stage {
        case .new: false
        case .learning(_, let due), .relearning(_, let due): clock.day(at: due) <= today
        case .review(let due): due <= today
        }
    }

    /// The chance of remembering it today, or nothing for a card never seen.
    func retrievability(on today: Day) -> Double? {
        guard let memory, let lastAnswered else { return nil }
        return memory.retrievability(after: Double(today - lastAnswered))
    }
}

/// The ways a deck's cards can be narrowed down.
enum CardFilter: String, CaseIterable, Sendable, Identifiable {
    case all, new, learning, known, difficult

    var id: String { rawValue }
}

extension Card {
    /// Forgotten again and again, or hard from the start.
    var isDifficult: Bool { lapses >= 2 || (memory?.difficulty ?? 0) >= 7.5 }

    /// How firmly it is held: 0 for a card never seen, 1 once it is known. Stability grows by multiplying, so a
    /// line as long as the number itself would hardly move for the first weeks. Its square root does.
    var strength: Double {
        guard let memory else { return 0 }
        return isKnown ? 1 : min((memory.stability / Self.knownStability).squareRoot(), 0.96)
    }

    func matches(_ filter: CardFilter) -> Bool {
        switch filter {
        case .all: true
        case .new: isNew
        case .learning: !isNew && !isKnown
        case .known: isKnown
        case .difficult: isDifficult
        }
    }

    /// Whether any of its words contain this, whatever the case or accents.
    func contains(_ text: String) -> Bool {
        [front, back, example, exampleMeaning, note].contains { $0?.localizedStandardContains(text) == true }
    }
}
