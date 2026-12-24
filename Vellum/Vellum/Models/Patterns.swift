import Foundation

/// Everything written on one day.
struct DayPages: Equatable, Identifiable, Sendable {
    let day: LocalDay
    /// Newest first.
    let entries: [Entry]
    var id: Int { day.id }

    /// The mood the day is lit in: its most frequent, and on a tie the one it ended with.
    var mood: Mood? {
        let counts = entries.reduce(into: [Mood: Int]()) { $0[$1.mood, default: 0] += 1 }
        let most = counts.values.max()
        return entries.filter { counts[$0.mood] == most }.max { $0.createdAt < $1.createdAt }?.mood
    }

    /// Days that have writing, newest first.
    static func grouped(_ entries: [Entry]) -> [DayPages] {
        Dictionary(grouping: entries, by: \.day)
            .map { DayPages(day: $0.key, entries: $0.value.sorted(by: Entry.newestFirst)) }
            .sorted { $0.day > $1.day }
    }
}

/// One month, with every day in it whether or not anything was written.
struct JournalMonth: Equatable, Identifiable, Sendable {
    let month: YearMonth
    let days: [DayPages]
    var id: Int { month.id }

    init(month: YearMonth, entries: [Entry]) {
        let byDay = Dictionary(grouping: entries.filter { $0.day.yearMonth == month }, by: \.day)
        self.month = month
        days = month.days.map { DayPages(day: $0, entries: (byDay[$0] ?? []).sorted(by: Entry.newestFirst)) }
    }

    var pageCount: Int { days.reduce(0) { $0 + $1.entries.count } }

    /// The mood most of its pages were kept in. Ties go to the first declared.
    var prevailing: Mood? {
        let counts = days.flatMap(\.entries).reduce(into: [Mood: Int]()) { $0[$1.mood, default: 0] += 1 }
        guard let most = counts.values.max() else { return nil }
        return Mood.allCases.first { counts[$0] == most }
    }

    /// One plain sentence.
    var summary: String {
        guard let prevailing else { return "Nothing written" }
        return "\(pageCount == 1 ? "1 page" : "\(pageCount) pages"), mostly \(prevailing.name.lowercased())"
    }

    /// Every month from the first page to this one, newest first.
    static func all(_ entries: [Entry], upTo current: YearMonth) -> [JournalMonth] {
        guard let first = entries.map(\.day.yearMonth).min() else { return [] }
        let latest = max(current, entries.map(\.day.yearMonth).max() ?? current)
        let grouped = Dictionary(grouping: entries, by: \.day.yearMonth)
        return (first.id...latest.id).reversed().map { id in
            let month = latest.adding(months: id - latest.id)
            return JournalMonth(month: month, entries: grouped[month] ?? [])
        }
    }
}

/// Which moods and tags turn up on the same page, and how often.
struct Company: Equatable, Sendable {
    struct Pair: Equatable, Hashable, Identifiable, Sendable {
        let mood: Mood
        let tag: String
        let count: Int
        /// How much more often the two meet than chance would arrange. 1 means unrelated.
        let lift: Double
        var id: String { "\(mood.rawValue)/\(tag)" }
    }

    let moods: [(mood: Mood, count: Int)]
    let tags: [(tag: String, count: Int)]
    let pairs: [Pair]

    init(entries: [Entry], tagLimit: Int = 6) {
        let moodCounts = entries.reduce(into: [Mood: Int]()) { $0[$1.mood, default: 0] += 1 }
        moods = Mood.allCases.compactMap { mood in moodCounts[mood].map { (mood, $0) } }
            .sorted { $0.count > $1.count }

        let ranked = TagName.ranked(in: entries).prefix(tagLimit)
        tags = ranked.map { tag in (tag, entries.filter { $0.tags.contains(tag) }.count) }

        var pairs: [Pair] = []
        for (mood, moodCount) in moods {
            for (tag, tagCount) in tags {
                let together = entries.filter { $0.mood == mood && $0.tags.contains(tag) }.count
                guard together > 0 else { continue }
                let expected = Double(moodCount) * Double(tagCount) / Double(entries.count)
                pairs.append(Pair(mood: mood, tag: tag, count: together, lift: Double(together) / expected))
            }
        }
        self.pairs = pairs
    }

    static func == (lhs: Company, rhs: Company) -> Bool {
        lhs.pairs == rhs.pairs
            && lhs.moods.map(\.mood) == rhs.moods.map(\.mood) && lhs.moods.map(\.count) == rhs.moods.map(\.count)
            && lhs.tags.map(\.tag) == rhs.tags.map(\.tag) && lhs.tags.map(\.count) == rhs.tags.map(\.count)
    }

    /// The pair most worth remarking on: well above chance, and seen at least twice so that a
    /// single coincidence never gets presented as a habit.
    var closest: Pair? {
        pairs.filter { $0.count >= 2 && $0.lift > 1 }
            .max { ($0.lift * Double($0.count).squareRoot(), $0.id) < ($1.lift * Double($1.count).squareRoot(), $1.id) }
    }

    /// The moods found with a tag, most frequent first.
    func pairs(for tag: String) -> [Pair] {
        pairs.filter { $0.tag == tag }.sorted { ($1.count, $0.id) < ($0.count, $1.id) }
    }
}
