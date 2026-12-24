import Foundation

/// What a deck's stone is cut to and made of. Kept as names so that the models know nothing of how it is drawn.
struct StoneChoice: Hashable, Codable, Sendable {
    enum Cut: String, CaseIterable, Codable, Sendable { case round, cushion, pear, emerald, hexagon, kite }
    enum Body: String, CaseIterable, Codable, Sendable { case clear, smoke, black }

    var cut: Cut
    var body = Body.clear
    /// Picks the crystal it is cut from, so no two decks start from the same rock.
    var seed: UInt64
}

struct Deck: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    var name: String
    /// What the front of each card is, in a few words.
    var subject: String
    /// The language of the fronts, as a BCP 47 tag, if they can be read aloud.
    var language: String?
    var stone: StoneChoice
    /// How its cards were last asked.
    var mode = StudyMode.recall
    var cards: [Card]

    init(id: UUID = UUID(), name: String, subject: String = "", language: String? = nil, stone: StoneChoice, cards: [Card] = []) {
        (self.id, self.name, self.subject, self.language, self.stone, self.cards) = (id, name, subject, language, stone, cards)
    }

    var knownCount: Int { cards.count(where: \.isKnown) }
    /// How much of the stone has been cut: the share of its words that are known.
    var share: Double { cards.isEmpty ? 0 : Double(knownCount) / Double(cards.count) }
}
