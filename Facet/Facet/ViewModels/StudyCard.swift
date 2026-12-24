import Foundation

/// A card as the study screen shows it. Which side is asked and which is the answer depends on the mode.
struct StudyCard: Identifiable, Hashable, Sendable {
    let id: Card.ID
    let question: String
    let answer: String
    let example: String?
    let exampleMeaning: String?
    let note: String?
    /// The meanings to choose from, in the order they are shown. Empty unless one is to be chosen.
    let options: [String]
    /// How the question is being asked. Not always how the person asked to be asked: see `init`.
    let mode: StudyMode
    /// How long until it is seen again, under each answer.
    let waits: [Grade: String]
    /// Counts showings, so the same card coming round again is still a new arrival.
    let showing: Int

    init(_ card: Card, mode: StudyMode, among cards: [Card], waits: [Grade: String], showing: Int) {
        var mode = mode, options: [String] = []
        if mode == .choose {
            options = Self.options(for: card, among: cards, showing: showing)
            // With nothing to tell it apart from, a choice is no question at all.
            if options.count < 2 { mode = .recall }
        }
        // The word is what is worth writing, unless it is in a script most keyboards here cannot type.
        let isSwapped = mode == .type && Self.isTypeable(card.front)
        id = card.id
        (question, answer) = isSwapped ? (card.back, card.front) : (card.front, card.back)
        (example, exampleMeaning, note) = (card.example, card.exampleMeaning, card.note)
        (self.options, self.mode, self.waits, self.showing) = (options, mode, waits, showing)
    }

    static func isTypeable(_ word: String) -> Bool { word.unicodeScalars.allSatisfy { $0.value < 0x2E80 } }

    /// The right meaning and up to three others from the same deck, shuffled the same way each time it is asked for.
    private static func options(for card: Card, among cards: [Card], showing: Int) -> [String] {
        let bytes = card.id.uuid
        var chance = Xorshift(seed: UInt64(bytes.15) << 16 | UInt64(bytes.12) << 8 | UInt64(showing) + 1)
        for _ in 0..<4 { _ = chance.next() }
        var others = Array(Set(cards.map(\.back)).subtracting([card.back])).sorted(), picked: [String] = []
        while picked.count < 3, !others.isEmpty { picked.append(others.remove(at: Int(chance.next() * Double(others.count)))) }
        picked.insert(card.back, at: Int(chance.next() * Double(picked.count + 1)))
        return picked
    }
}

struct StudySession: Hashable, Sendable {
    var card: StudyCard
    var left: Int
    var share: Double
}

/// What became of a typed or chosen answer.
struct StudyVerdict: Hashable, Sendable {
    /// "Right", "Nearly".
    var line: String
    var given: String
    /// The answer letter by letter, when it was typed and something was off.
    var letters: [AnswerCheck.Letter]
    /// The grade put forward. The person can still choose another.
    var suggestion: Grade
}

struct StudySummary: Hashable, Sendable {
    var answered: Int
    var remembered: Int
    /// Words that became known, and words that stopped being known.
    var gained: Int
    var lost: Int
    /// How much of the stone was cut before the session, and is now.
    var before: Double
    var share: Double
    var minutes: Double
}
