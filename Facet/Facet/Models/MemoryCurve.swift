import Foundation

/// How many words are remembered, day by day: over the last weeks, and over the next if nothing more were reviewed.
///
/// Nothing is stored for this. Each card's answers are played back through `Memory`, and the chances of remembering
/// are added up. Two words at one in two count as one word.
struct MemoryCurve: Hashable, Sendable {
    let first: Day
    let today: Day
    /// One for each day from `first`.
    let words: [Double]

    var now: Double { words[today - first] }
    var end: Double { words.last ?? 0 }

    init(_ library: Library, today: Day, back: Int = 30, ahead: Int = 30) {
        let first = today - back
        self.first = first
        self.today = today
        var words = [Double](repeating: 0, count: back + ahead + 1)
        let present = Set(library.decks.lazy.flatMap(\.cards).map(\.id))
        for (card, reviews) in Dictionary(grouping: library.reviews, by: \.card) where present.contains(card) {
            var memory: Memory?, last = first
            var next = reviews[...]
            for slot in words.indices {
                let day = first + slot
                while let review = next.first, review.day <= day {
                    memory = memory?.answered(review.grade, after: max(0, review.day - last)) ?? Memory(first: review.grade)
                    last = review.day
                    next = next.dropFirst()
                }
                if let memory { words[slot] += memory.retrievability(after: Double(day - last)) }
            }
        }
        self.words = words
    }
}

extension Library {
    /// Minutes spent on each of the last so many days, today last.
    func minutes(days: Int, today: Day) -> [Double] {
        var seconds = [Double](repeating: 0, count: days)
        for review in reviews.reversed() {
            let ago = today - review.day
            guard ago < days else { break }
            if ago >= 0 { seconds[days - 1 - ago] += review.seconds }
        }
        return seconds.map { $0 / 60 }
    }
}
