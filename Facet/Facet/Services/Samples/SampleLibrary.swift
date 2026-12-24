import Foundation

/// Five decks that look as if somebody has been using them.
///
/// Nothing about their progress is typed in. Each deck is really studied, card by card and day by day, through the
/// app's own scheduler, by an imaginary person who remembers about as well as the scheduler expects. So every
/// interval, forecast and chart in the first run is one the app could have produced.
enum SampleLibrary {
    private struct Plan {
        var id: String, name: String, subject: String, language: String?
        var stone: StoneChoice
        var cards: [Card]
        /// Days ago the deck was begun, new cards a day, and days ago it was last opened.
        var began: Int, pace: Int, rested: Int
        /// How often the imaginary person does better or worse than expected.
        var talent: Double
    }

    private static let plans = [
        Plan(id: "5A", name: "Spanish verbs", subject: "Everyday verbs", language: "es-ES", stone: StoneChoice(cut: .round, seed: 5),
             cards: spanishVerbs, began: 40, pace: 2, rested: 7, talent: 0),
        Plan(id: "6B", name: "Hiragana", subject: "The basic signs", language: "ja-JP", stone: StoneChoice(cut: .kite, body: .smoke, seed: 12),
             cards: hiragana, began: 30, pace: 2, rested: 1, talent: 0.0),
        Plan(id: "7C", name: "Italian food", subject: "Market and kitchen", language: "it-IT", stone: StoneChoice(cut: .cushion, seed: 21),
             cards: italianFood, began: 48, pace: 3, rested: 2, talent: -0.03),
        Plan(id: "8D", name: "Constellations", subject: "Names in the sky", language: nil, stone: StoneChoice(cut: .hexagon, body: .black, seed: 8),
             cards: constellations, began: 160, pace: 4, rested: 0, talent: 0.12),
        Plan(id: "9E", name: "Typography", subject: "Parts of a letter", language: nil, stone: StoneChoice(cut: .emerald, seed: 3),
             cards: typographyTerms, began: 0, pace: 0, rested: 0, talent: 0)
    ]

    static func make(today: Day, clock: DayClock) -> Library {
        var library = Library()
        for plan in plans {
            let deck = Deck(id: identifier(plan.id, 0), name: plan.name, subject: plan.subject, language: plan.language, stone: plan.stone,
                            cards: plan.cards.enumerated().map { index, card in
                                Card(id: identifier(plan.id, index + 1), front: card.front, back: card.back, example: card.example,
                                     exampleMeaning: card.exampleMeaning, note: card.note)
                            })
            let (studied, reviews) = study(deck, plan, today: today, clock: clock)
            library.decks.append(studied)
            library.reviews += reviews
        }
        library.reviews.sort { $0.day < $1.day }
        return library
    }

    static func deckID(_ index: Int) -> Deck.ID { identifier(plans[min(max(index, 0), plans.count - 1)].id, 0) }

    static func cardID(_ deck: Int, _ card: Int) -> Card.ID { identifier(plans[min(max(deck, 0), plans.count - 1)].id, card + 1) }

    static func stone(_ index: Int) -> StoneChoice { plans[min(max(index, 0), plans.count - 1)].stone }

    private static func study(_ deck: Deck, _ plan: Plan, today: Day, clock: DayClock) -> (Deck, [Review]) {
        guard plan.pace > 0 else { return (deck, []) }
        let scheduler = Scheduler()
        var deck = deck, reviews: [Review] = [], chance = Xorshift(seed: plan.stone.seed &* 7_919 + 13), next = 0
        for ago in stride(from: plan.began, through: max(1, plan.rested), by: -1) {
            let day = today - ago, start = FixedTime(day, hour: 20, timeZone: clock.timeZone).now
            // People miss days. This one misses about one in nine.
            guard chance.next() > 0.11 else { continue }
            let met = min(deck.cards.count, next + plan.pace)
            var queue = deck.cards.indices.filter { deck.cards[$0].isDue(on: day, clock: clock) } + Array(next..<met)
            next = met
            var turn = 0
            while turn < queue.count, turn < 200 {
                let index = queue[turn], card = deck.cards[index]
                let expected = card.isNew ? 0.72 : min(0.99, (card.retrievability(on: day) ?? 0.9) + plan.talent)
                let luck = chance.next()
                let grade: Grade = luck > expected ? .again : luck > expected * 0.86 ? .hard : luck < 0.10 ? .easy : .good
                deck.cards[index] = scheduler.answer(card, grade, at: start.addingTimeInterval(Double(turn) * 13), clock: clock)
                reviews.append(Review(card: card.id, deck: deck.id, day: day, grade: grade, wasNew: card.isNew, seconds: 6 + chance.next() * 14))
                // Still in its first steps, so it comes round again before the session ends.
                if case .review = deck.cards[index].stage {} else { queue.append(index) }
                turn += 1
            }
        }
        return (deck, reviews)
    }

    /// The same identifiers every time, so that a launch argument or a test can name a deck.
    private static func identifier(_ deck: String, _ index: Int) -> UUID {
        UUID(uuidString: "FACE7000-00\(deck)-4000-8000-" + String(format: "%012X", index &* 2_654_435_761 & 0xFFFF_FFFF)) ?? UUID()
    }
}
