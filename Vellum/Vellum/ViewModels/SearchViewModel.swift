import Foundation
import Observation

struct SearchResult: Identifiable, Equatable, Sendable {
    let entry: Entry
    let excerpt: Excerpt
    var id: UUID { entry.id }
}

/// Every page, newest first, narrowed by words, moods and one tag.
@MainActor
@Observable
final class SearchViewModel {
    private(set) var state: LoadState<[SearchResult]> = .loading
    private(set) var tags: [String] = []
    private(set) var moods: [Mood] = []
    private(set) var totalCount = 0
    private(set) var filter = PageFilter()

    private let repository: any JournalRepository
    private let clock: JournalClock
    private var shelf: [(entry: Entry, folded: FoldedText)] = []

    init(repository: any JournalRepository, clock: JournalClock = .live) {
        self.repository = repository
        self.clock = clock
    }

    var today: LocalDay { clock.today }

    func follow() async {
        let changes = await repository.changes()
        await load()
        for await change in changes where change == .entries { await refresh() }
    }

    func load() async {
        state = .loading
        await refresh()
    }

    func refresh() async {
        do {
            let entries = try await repository.entries()
            // Folding is the slow part of a search, so it happens here rather than on every keystroke.
            shelf = entries.map { ($0, FoldedText($0.text)) }
            totalCount = entries.count
            tags = TagName.ranked(in: entries)
            moods = Mood.allCases.filter { mood in entries.contains { $0.mood == mood } }
            // A filter whose last entry has just been deleted would strand the reader on nothing.
            if let tag = filter.tag, !tags.contains(tag) { filter.tag = nil }
            filter.moods.formIntersection(moods)
            arrange()
        } catch is CancellationError {
            return
        } catch {
            state = .failed(JournalFailure(error))
        }
    }

    func search(_ query: String) {
        filter.query = query
        rearrange()
    }

    func toggle(_ mood: Mood) {
        filter.moods.formSymmetricDifference([mood])
        rearrange()
    }

    func toggle(tag: String) {
        filter.tag = filter.tag == tag ? nil : tag
        rearrange()
    }

    func clearFilter() {
        filter = PageFilter()
        rearrange()
    }

    /// Filtering only makes sense over pages that are on screen; while loading or failed there are none.
    private func rearrange() {
        if state.value != nil { arrange() }
    }

    private func arrange() {
        guard !shelf.isEmpty else {
            state = .empty
            return
        }
        let words = filter.words
        state = .loaded(shelf.filter { filter.admits($0.entry, folded: $0.folded) }.map { item in
            SearchResult(entry: item.entry, excerpt: Excerpt(item.entry.text, matches: words.flatMap { item.folded.ranges(of: $0) }))
        })
    }
}
