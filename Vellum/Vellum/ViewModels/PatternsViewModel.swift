import Foundation
import Observation

struct PatternsContent: Equatable, Sendable {
    var month: JournalMonth
    var company: Company
    var weave: Weave
}

/// A month of light, and one thing worth saying about it.
@MainActor
@Observable
final class PatternsViewModel {
    private(set) var state: LoadState<PatternsContent> = .loading
    private(set) var month: YearMonth
    /// The tag being looked at by itself.
    private(set) var tag: String?

    private let repository: any JournalRepository
    private let clock: JournalClock
    private var entries: [Entry] = []

    init(repository: any JournalRepository, clock: JournalClock = .live) {
        self.repository = repository
        self.clock = clock
        month = clock.today.yearMonth
    }

    var today: LocalDay { clock.today }
    var firstMonth: YearMonth { entries.map(\.day.yearMonth).min() ?? today.yearMonth }
    var canGoBack: Bool { month > firstMonth }
    var canGoForward: Bool { month < today.yearMonth }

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
            entries = try await repository.entries()
            arrange()
        } catch is CancellationError {
            return
        } catch {
            state = .failed(JournalFailure(error))
        }
    }

    func turn(by months: Int) {
        let next = month.adding(months: months)
        guard next >= firstMonth, next <= today.yearMonth, next != month else { return }
        month = next
        tag = nil
        if state.value != nil { arrange() }
    }

    /// Choosing the same tag twice lets go of it.
    func look(at tag: String) {
        self.tag = self.tag == tag ? nil : tag
        if state.value != nil { arrange() }
    }

    private func arrange() {
        guard !entries.isEmpty else {
            state = .empty
            return
        }
        let shown = JournalMonth(month: month, entries: entries)
        let company = Company(entries: shown.days.flatMap(\.entries))
        if let tag, !company.tags.contains(where: { $0.tag == tag }) { self.tag = nil }
        state = .loaded(PatternsContent(month: shown, company: company, weave: Weave(shown, tag: tag)))
    }

    /// One plain sentence: about the tag being looked at, else the closest pair, else the month as a whole.
    var remark: String {
        guard let content = state.value else { return "" }
        let company = content.company
        if let tag, let best = company.pairs(for: tag).first {
            let total = company.tags.first { $0.tag == tag }?.count ?? best.count
            if total == 1 { return "One page about \(tag), and it was \(best.mood.name.lowercased())." }
            guard best.count * 2 > total else { return "\(total) pages about \(tag), in \(company.pairs(for: tag).count) different moods." }
            let share = best.count == total ? (total == 2 ? "both of them" : "all \(total)") : "\(best.count) of \(total)"
            return "Pages about \(tag) were mostly \(best.mood.name.lowercased()), \(share)."
        }
        if let pair = company.closest, let total = company.moods.first(where: { $0.mood == pair.mood })?.count {
            let mood = pair.mood.name.lowercased(), tag = pair.tag.prefix(1).uppercased() + pair.tag.dropFirst()
            if pair.count == total { return "\(tag) was on every \(mood) page this month." }
            return "\(tag) was on \(pair.count) of the \(total) \(mood) pages."
        }
        guard let prevailing = content.month.prevailing else { return "Nothing written this month." }
        let count = content.month.pageCount
        if count == 1 { return "One page, and it was \(prevailing.name.lowercased())." }
        return "Mostly \(prevailing.name.lowercased()), over \(count) pages."
    }
}
