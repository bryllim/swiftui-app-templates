import Foundation
import Observation

/// One deck as home shows it.
struct HomeDeck: Identifiable, Hashable, Sendable {
    /// How the stone should carry itself.
    enum Condition: Hashable, Sendable { case untouched, inProgress, overdue, finished }

    let id: Deck.ID
    let name: String
    let stone: StoneChoice
    let share: Double
    let condition: Condition
    /// The one large line: "18 to review".
    let headline: String
    /// The quiet line under it: "About 4 minutes".
    let detail: String
    /// What the button says, or nothing when there is nothing to do.
    let action: String?
    let dueCount: Int
    /// Cards due on each day from today.
    let ahead: [Int]
    let today: Day

    init(_ deck: Deck, _ today: DeckToday, on day: Day, secondsPerAnswer: Double) {
        id = deck.id
        name = deck.name
        stone = deck.stone
        share = deck.share
        ahead = today.ahead
        dueCount = today.due.count
        self.today = day
        let known = deck.knownCount, time = Wording.time(answers: today.count, secondsEach: secondsPerAnswer)
        condition = known == deck.cards.count && known > 0 ? .finished : today.isOverdue ? .overdue
            : deck.cards.allSatisfy(\.isNew) ? .untouched : .inProgress
        if !today.due.isEmpty {
            headline = "\(today.due.count) to review"
            detail = today.fresh.isEmpty ? time : "\(time), with \(today.fresh.count) new"
            action = "Review"
        } else if !today.fresh.isEmpty {
            headline = condition == .untouched ? "\(deck.cards.count) to learn" : "\(today.fresh.count) new"
            detail = condition == .untouched ? "\(today.fresh.count) today. \(time)" : time
            action = condition == .untouched ? "Start" : "Learn"
        } else {
            headline = condition == .finished ? "All \(known) known" : "Nothing due"
            let next = today.ahead.firstIndex { $0 > 0 }
            detail = next.map { "Next review \(Wording.soon($0))" } ?? (deck.cards.isEmpty ? "No cards in it yet" : "Nothing for two weeks")
            action = nil
        }
    }
}

@MainActor
@Observable
final class HomeViewModel: ScreenModel {
    private(set) var state = LoadState<[HomeDeck]>.loading
    /// The deck in front. Starts on the one most worth reviewing and then stays where it was put.
    var focus: Deck.ID?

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
            let decks = library.decksByNeed(today: today, clock: clock).map {
                HomeDeck($0.deck, $0.today, on: today, secondsPerAnswer: library.secondsPerAnswer)
            }
            guard let first = decks.first else { return state = .empty }
            // The order is kept while home is open, so a deck does not jump away from under a finger.
            let order = state.value?.map(\.id) ?? []
            let known = decks.filter { order.contains($0.id) }.sorted { (order.firstIndex(of: $0.id) ?? 0) < (order.firstIndex(of: $1.id) ?? 0) }
            state = .loaded(known + decks.filter { !order.contains($0.id) })
            if focus == nil || !decks.contains(where: { $0.id == focus }) { focus = first.id }
        } catch {
            state.fail(error)
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    /// Fills an empty library with the sample decks.
    func addSamples() async {
        do {
            let time = time
            try await repository.update { library in
                let clock = time.dayClock(rolloverHour: library.settings.rolloverHour)
                let samples = SampleLibrary.make(today: clock.day(at: time.now), clock: clock)
                library.decks += samples.decks.filter { sample in !library.decks.contains { $0.id == sample.id } }
                if library.reviews.isEmpty { library.reviews = samples.reviews }
            }
        } catch {
            state.fail(error)
        }
    }

    var focused: HomeDeck? { state.value?.first { $0.id == focus } }

    private var index: Int? { state.value?.firstIndex { $0.id == focus } }

    func neighbour(_ step: Int) -> HomeDeck? {
        guard let decks = state.value, let index, decks.indices.contains(index + step) else { return nil }
        return decks[index + step]
    }
}
