import Foundation
import Observation

struct ProgressSummary: Hashable, Sendable {
    var known: Int
    var total: Int
    var curve: MemoryCurve
    /// Minutes on each of the last two weeks' days, today last.
    var minutes: [Double]
    /// Cards due on each of the next two weeks' days, today first.
    var ahead: [Int]
    var today: Day

    /// The day a chart opens on when nobody is touching it.
    var curveToday: Int { today - curve.first }

    // MARK: Read aloud, and under the finger

    /// "103 words", "Remembered today".
    func curve(at index: Int) -> (value: String, day: String) {
        let day = curve.first + index, words = Int(curve.words[index].rounded())
        let when = day == today ? "Remembered today" : day < today ? "Remembered on \(Wording.date(day))" : "Left on \(Wording.date(day)), if you stopped now"
        return (Wording.plural(words, "word"), when)
    }

    /// "6 minutes yesterday", "Nothing on Tuesday 22 December".
    func minutes(at index: Int) -> String {
        let ago = minutes.count - 1 - index
        return "\(Wording.minutes(minutes[index])) \(ago == 0 ? "today" : ago == 1 ? "yesterday" : "on \(Wording.dayAndDate(today - ago))")"
    }

    /// "31 cards today", "4 cards on Thursday 31 December".
    func ahead(at index: Int) -> String {
        "\(Wording.plural(ahead[index], "card")) \(index == 0 ? "today" : index == 1 ? "tomorrow" : "on \(Wording.dayAndDate(today + index))")"
    }

    /// The middle one of the days on which anything was done.
    var usualMinutes: String {
        let days = minutes.filter { $0 > 0 }.sorted()
        guard !days.isEmpty else { return "Nothing in the last two weeks" }
        return "About \(Wording.plural(max(1, Int(days[days.count / 2].rounded())), "minute")) on a usual day"
    }

    var note: String { "\(known) of \(total) words \(known == 1 ? "is" : "are") known, which means safe for three weeks or more." }
}

/// What has been learned across every deck, the time it took, and what is coming.
@MainActor
@Observable
final class ProgressViewModel: ScreenModel {
    private(set) var state = LoadState<ProgressSummary>.loading
    let repository: any LibraryRepository
    private let time: any TimeSource

    init(repository: any LibraryRepository, time: any TimeSource) {
        self.repository = repository
        self.time = time
    }

    func load() async {
        do {
            let library = try await repository.library()
            let clock = time.dayClock(rolloverHour: library.settings.rolloverHour), today = clock.day(at: time.now)
            guard !library.reviews.isEmpty, library.decks.contains(where: { !$0.cards.isEmpty }) else { return state = .empty }
            // Every answer ever given is played back for the curve, which is no work for the main thread.
            let summary = await Task.detached(priority: .userInitiated) { Self.summary(of: library, today: today, clock: clock) }.value
            state = .loaded(summary)
        } catch {
            state.fail(error)
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    nonisolated private static func summary(of library: Library, today: Day, clock: DayClock) -> ProgressSummary {
        var ahead = [Int](repeating: 0, count: DeckToday.horizon)
        for deck in library.decks {
            for (day, count) in DeckToday(deck, in: library, today: today, clock: clock).ahead.enumerated() { ahead[day] += count }
        }
        return ProgressSummary(known: library.decks.reduce(0) { $0 + $1.knownCount }, total: library.decks.reduce(0) { $0 + $1.cards.count },
                               curve: MemoryCurve(library, today: today), minutes: library.minutes(days: 14, today: today), ahead: ahead, today: today)
    }
}
