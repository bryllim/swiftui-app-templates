import Foundation

/// What one deck asks for today, and over the days after it.
struct DeckToday: Hashable, Sendable {
    /// Cards already met that are due now or are overdue.
    let due: [Card]
    /// New cards offered today, within the daily limit.
    let fresh: [Card]
    /// Cards falling due on each day from today. The first entry is today, overdue cards included.
    let ahead: [Int]
    /// How much is at risk: the forgetting that has already happened, summed over the cards that are due.
    let fading: Double
    /// Days since the oldest card that is due should have been seen.
    let latest: Int

    static let horizon = 14

    init(_ deck: Deck, in library: Library, today: Day, clock: DayClock) {
        due = deck.cards.filter { $0.isDue(on: today, clock: clock) }
            .sorted { ($0.retrievability(on: today) ?? 1, $0.front) < ($1.retrievability(on: today) ?? 1, $1.front) }
        fresh = Array(deck.cards.lazy.filter(\.isNew).prefix(library.newAllowance(for: deck.id, on: today)))
        var ahead = [Int](repeating: 0, count: Self.horizon)
        var latest = 0
        for card in deck.cards {
            guard let day = card.dueDay(clock: clock) else { continue }
            let slot = max(0, day - today)
            if slot < Self.horizon { ahead[slot] += 1 }
            latest = max(latest, today - day)
        }
        self.ahead = ahead
        self.latest = latest
        fading = due.reduce(0) { $0 + 1 - ($1.retrievability(on: today) ?? 1) }
    }

    var count: Int { due.count + fresh.count }
    /// Overdue long enough that the stone has lost its light.
    var isOverdue: Bool { latest >= 7 && due.count >= 5 }
}

extension Card {
    func dueDay(clock: DayClock) -> Day? {
        switch stage {
        case .new: nil
        case .learning(_, let due), .relearning(_, let due): clock.day(at: due)
        case .review(let due): due
        }
    }
}

extension Library {
    /// Decks with the one most worth reviewing first: whatever is slipping away fastest, then anything new, then
    /// whatever comes round soonest.
    func decksByNeed(today: Day, clock: DayClock) -> [(deck: Deck, today: DeckToday)] {
        decks.map { ($0, DeckToday($0, in: self, today: today, clock: clock)) }.sorted { a, b in
            if (a.1.due.isEmpty) != (b.1.due.isEmpty) { return !a.1.due.isEmpty }
            if a.1.fading != b.1.fading { return a.1.fading > b.1.fading }
            if (a.1.fresh.isEmpty) != (b.1.fresh.isEmpty) { return !a.1.fresh.isEmpty }
            return (a.1.ahead.firstIndex { $0 > 0 } ?? 99) < (b.1.ahead.firstIndex { $0 > 0 } ?? 99)
        }
    }

    /// How long an answer usually takes this person, from the last couple of hundred.
    var secondsPerAnswer: Double {
        let recent = reviews.suffix(200)
        guard recent.count >= 20 else { return 13 }
        // Nobody spends four minutes on a word; they put the phone down.
        return min(max(recent.reduce(0) { $0 + min($1.seconds, 60) } / Double(recent.count), 4), 40)
    }
}
