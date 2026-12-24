import Foundation
import Observation

/// One sheet in the pile.
enum PileSheet: Equatable, Identifiable, Sendable {
    /// Today before anything is kept: a question, or a page half-written.
    case open(Draft?)
    case day(DayPages)
    /// An older page come back for today.
    case echo(Echo)

    var id: String {
        switch self {
        case .open: "open"
        case .day(let page): "day \(page.id)"
        case .echo: "echo"
        }
    }

    var mood: Mood? {
        switch self {
        case .open(let draft): draft?.mood
        case .day(let page): page.mood
        case .echo(let echo): echo.entry.mood
        }
    }
}

struct PagesContent: Equatable, Sendable {
    var today: LocalDay
    /// Days with writing, newest first. Today is only among them once something is written.
    var days: [DayPages]
    /// The same pages by month, newest first, with the empty days left in.
    var months: [JournalMonth]
    var draft: Draft?
    var echo: Echo?

    var hasToday: Bool { days.first?.day == today }

    /// The pile from the top. The older page lies second, where it's met without being in the way.
    var sheets: [PileSheet] {
        var sheets = days.map(PileSheet.day)
        if !hasToday || draft != nil { sheets.insert(.open(draft), at: 0) }
        if let echo { sheets.insert(.echo(echo), at: min(1, sheets.count)) }
        return sheets
    }
}

/// Home: every day as a sheet, and what is half-written.
@MainActor
@Observable
final class PagesViewModel {
    private(set) var state: LoadState<PagesContent> = .loading
    private(set) var today: LocalDay
    private(set) var prompt: String
    private var swaps: Int

    private let repository: any JournalRepository
    private let clock: JournalClock
    private let deck: PromptDeck
    private let memory: any PromptMemory

    init(
        repository: any JournalRepository, clock: JournalClock = .live,
        deck: PromptDeck = PromptDeck(), memory: any PromptMemory = StoredPromptMemory()
    ) {
        self.repository = repository
        self.clock = clock
        self.deck = deck
        self.memory = memory
        let today = clock.today
        let swaps = memory.swaps(on: today)
        self.today = today
        self.swaps = swaps
        prompt = deck.prompt(for: today, swaps: swaps)
    }

    var timeZone: TimeZone { clock.timeZone() }

    /// Subscribes before the first read, so nothing saved in between can be missed.
    func follow() async {
        let changes = await repository.changes()
        await load()
        for await _ in changes { await refresh() }
    }

    func load() async {
        state = .loading
        await refresh()
    }

    /// Re-reads without going back through loading. Also what brings the date up to date at midnight
    /// and after a flight.
    func refresh() async {
        turnToToday()
        do {
            let entries = try await repository.entries()
            let draft: Draft?
            do {
                draft = try await repository.draft(for: .newPage).flatMap { $0.isBlank ? nil : $0 }
            } catch JournalFailure.unavailable where !entries.isEmpty {
                // The finished pages can still be read. The half-written one comes back when its file does.
                draft = nil
            }
            if entries.isEmpty, draft == nil {
                state = .empty
            } else {
                state = .loaded(PagesContent(
                    today: today,
                    days: DayPages.grouped(entries),
                    months: JournalMonth.all(entries, upTo: today.yearMonth),
                    draft: draft,
                    echo: Echo.find(on: today, in: entries)
                ))
            }
        } catch is CancellationError {
            return
        } catch {
            state = .failed(JournalFailure(error))
        }
    }

    /// Leaves a damaged journal behind, kept under another name, and opens one with no pages.
    /// Returns false if that couldn't be done, in which case nothing has changed.
    func startOver() async -> Bool {
        do {
            try await repository.startOver()
        } catch JournalFailure.stillReadable {
            // It opens after all, so what is in it is shown instead.
        } catch {
            return false
        }
        await refresh()
        return true
    }

    func swapPrompt() {
        swaps += 1
        memory.remember(swaps: swaps, on: today)
        prompt = deck.prompt(for: today, swaps: swaps)
    }

    private func turnToToday() {
        let current = clock.today
        guard current != today else { return }
        today = current
        swaps = memory.swaps(on: current)
        prompt = deck.prompt(for: current, swaps: swaps)
    }
}
