import Foundation
import Observation

enum ReaderScope: Hashable, Sendable {
    case entry(UUID)
    case day(LocalDay)
}

/// Reading. The journal in the order it happened, open at one page, with the others on either side.
@MainActor
@Observable
final class ReaderViewModel {
    let scope: ReaderScope
    private(set) var state: LoadState<[Entry]> = .loading
    /// The page being read. Set by turning to another.
    var current: UUID?

    private let repository: any JournalRepository
    private let clock: JournalClock

    init(scope: ReaderScope, repository: any JournalRepository, clock: JournalClock = .live) {
        self.scope = scope
        self.repository = repository
        self.clock = clock
    }

    var timeZone: TimeZone { clock.timeZone() }
    var today: LocalDay { clock.today }

    private var pages: [Entry] { state.value ?? [] }
    private var place: Int? { pages.firstIndex { $0.id == current } }
    var entry: Entry? { place.map { pages[$0] } }
    var canGoBack: Bool { (place ?? 0) > 0 }
    var canGoForward: Bool { place.map { $0 < pages.count - 1 } ?? false }

    func turn(by count: Int) {
        guard let place, pages.indices.contains(place + count) else { return }
        current = pages[place + count].id
    }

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
            let entries = try await repository.entries().reversed().map { $0 }
            // If the page being read has gone, the one it was opened at is as good a place as any.
            if current == nil || !entries.contains(where: { $0.id == current }) { current = opening(in: entries) }
            state = current == nil ? .empty : .loaded(entries)
        } catch is CancellationError {
            return
        } catch {
            state = .failed(JournalFailure(error))
        }
    }

    private func opening(in entries: [Entry]) -> UUID? {
        switch scope {
        case .entry(let id): entries.first { $0.id == id }?.id
        // A day opens at the page its sheet shows, which is its latest.
        case .day(let day): entries.last { $0.day == day }?.id
        }
    }
}
