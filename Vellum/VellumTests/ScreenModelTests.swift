import Foundation
import Testing
@testable import Vellum

@MainActor
@Suite("Pages, Search, Reader and Patterns")
struct ScreenModelTests {
    private func page(_ repository: MockJournalRepository, clock: JournalClock = noon) -> PagesViewModel {
        PagesViewModel(repository: repository, clock: clock, memory: ForgetfulPromptMemory())
    }

    // MARK: Load states

    @Test("Every screen starts out loading, and is empty when the journal is")
    func loadingThenEmpty() async {
        let repository = MockJournalRepository()
        let (page, search) = (page(repository), SearchViewModel(repository: repository, clock: noon))
        let patterns = PatternsViewModel(repository: repository, clock: noon)
        let reader = ReaderViewModel(scope: .entry(UUID()), repository: repository, clock: noon)
        #expect(page.state.isLoading && search.state.isLoading && patterns.state.isLoading && reader.state.isLoading)
        await page.load(); await search.load(); await patterns.load(); await reader.load()
        #expect(page.state == .empty && search.state == .empty && patterns.state == .empty && reader.state == .empty)
    }

    @Test("A stalled journal keeps a screen loading")
    func stalled() async {
        let model = page(MockJournalRepository([entry()], behaviour: .stalled))
        let task = Task { await model.load() }
        try? await Task.sleep(for: .milliseconds(60))
        #expect(model.state.isLoading)
        task.cancel()
        await task.value
        #expect(model.state.failure == nil)
    }

    @Test("Failure, then retry")
    func retry() async {
        let repository = MockJournalRepository([entry()], behaviour: .failing)
        let (page, search) = (page(repository), SearchViewModel(repository: repository, clock: noon))
        let patterns = PatternsViewModel(repository: repository, clock: noon)
        await page.load(); await search.load(); await patterns.load()
        #expect(page.state.failure == .unreadable && search.state.failure == .unreadable && patterns.state.failure == .unreadable)
        await repository.behave(.normal)
        await page.load(); await search.load(); await patterns.load()
        #expect(page.state.value != nil && search.state.value != nil && patterns.state.value != nil)
    }

    // MARK: Pages

    @Test("One sheet a day, newest first, with the older page resurfacing")
    func today() async {
        let model = page(MockJournalRepository([
            entry("early", at: "2026-03-10T07:00:00Z"), entry("late", at: "2026-03-10T11:00:00Z"),
            entry("yesterday", at: "2026-03-09T11:00:00Z"), entry("a year back", at: "2025-03-10T11:00:00Z")
        ]))
        await model.load()
        #expect(model.state.value?.hasToday == true)
        #expect(model.state.value?.days.map { $0.entries.map(\.text) } == [["late", "early"], ["yesterday"], ["a year back"]])
        #expect(model.state.value?.echo?.entry.text == "a year back")
        #expect(model.state.value?.sheets.map(\.id).prefix(2).last == "echo")
    }

    @Test("Moves on at midnight and changes the question with it")
    func midnight() async {
        let time = MovableClock(moment("2026-03-10T23:59:00Z"))
        let model = page(MockJournalRepository([entry(at: "2026-03-10T09:00:00Z")]), clock: time.clock)
        await model.load()
        let before = model.prompt
        #expect(model.state.value?.hasToday == true)
        time.set(moment("2026-03-11T00:01:00Z"))
        await model.refresh()
        #expect(model.today.day == 11)
        #expect(model.state.value?.hasToday == false)
        #expect(model.prompt != before)
    }

    @Test("Flying east doesn't move old entries")
    func timeZoneChange() async {
        let time = MovableClock(moment("2026-01-03T23:40:00Z"), zone: lisbon)
        let model = page(MockJournalRepository([entry(at: "2026-01-03T23:30:00Z", zone: lisbon)]), clock: time.clock)
        await model.load()
        #expect(model.state.value?.hasToday == true)
        time.set(moment("2026-01-03T23:40:00Z"), zone: manila)
        await model.refresh()
        #expect(model.today == LocalDay(year: 2026, month: 1, day: 4))
        #expect(model.state.value?.hasToday == false)
    }

    @Test("Follows changes made elsewhere")
    func follows() async throws {
        let repository = MockJournalRepository([entry("one")])
        let model = page(repository)
        let task = Task { await model.follow() }
        #expect(await eventually { model.state.value?.days.first?.entries.count == 1 })
        try await repository.save(entry("two"))
        #expect(await eventually { model.state.value?.days.first?.entries.count == 2 })
        try await repository.saveDraft(Draft(text: "three"), for: .newPage)
        #expect(await eventually { model.state.value?.draft?.text == "three" })
        task.cancel()
    }

    // MARK: Search

    @Test("Results say where the words were found")
    func matches() async {
        let model = SearchViewModel(repository: MockJournalRepository([entry("Tea, then more tea")]), clock: noon)
        await model.load()
        #expect(model.state.value?.first?.excerpt.matches.isEmpty == true)
        model.search("tea")
        let excerpt = model.state.value?.first?.excerpt
        #expect(excerpt?.matches.map { String(excerpt?.text[$0] ?? "") } == ["Tea", "tea"])
    }

    @Test("Search, moods and tags narrow together, then clear")
    func filtering() async {
        let model = SearchViewModel(repository: MockJournalRepository([
            entry("Café with Zoë", .bright, tags: ["food"]), entry("Cafe alone", .low, tags: ["food"]),
            entry("Walk", .calm, tags: ["walking"])
        ]), clock: noon)
        await model.load()
        model.search("cafe")
        #expect(model.state.value?.count == 2)
        model.toggle(.low)
        #expect(model.state.value?.map(\.entry.text) == ["Cafe alone"])
        model.toggle(tag: "walking")
        #expect(model.state.value == [])
        model.clearFilter()
        #expect(model.state.value?.count == 3)
    }

    @Test("A tag filter lets go when its last page is deleted")
    func orphanedFilter() async throws {
        let only = entry("x", tags: ["rare"])
        let repository = MockJournalRepository([only, entry("y")])
        let model = SearchViewModel(repository: repository, clock: noon)
        await model.load()
        model.toggle(tag: "rare")
        try await repository.delete(id: only.id)
        await model.refresh()
        #expect(model.filter.tag == nil && model.state.value?.count == 1)
    }

    // MARK: Reader and Patterns

    @Test("Reading opens at the day's latest page and turns through the whole journal")
    func reading() async throws {
        let second = entry("second", at: "2026-03-10T11:00:00Z")
        let repository = MockJournalRepository([
            second, entry("first", at: "2026-03-10T07:00:00Z"), entry("later", at: "2026-03-11T07:00:00Z")
        ])
        let model = ReaderViewModel(scope: .day(LocalDay(year: 2026, month: 3, day: 10)), repository: repository, clock: noon)
        await model.load()
        #expect(model.state.value?.map(\.text) == ["first", "second", "later"])
        #expect(model.entry?.text == "second" && model.canGoBack && model.canGoForward)
        model.turn(by: 1)
        #expect(model.entry?.text == "later" && !model.canGoForward)
        model.turn(by: 1)
        #expect(model.entry?.text == "later")
        model.turn(by: -1)
        try await repository.delete(id: second.id)
        await model.refresh()
        #expect(model.entry?.text == "first")
    }

    @Test("Months stop at the first page and at today")
    func monthBounds() async {
        let model = PatternsViewModel(repository: MockJournalRepository([entry(at: "2026-02-10T09:00:00Z")]), clock: noon)
        await model.load()
        #expect(!model.canGoForward && model.canGoBack)
        model.turn(by: 1)
        #expect(model.month.month == 3)
        model.turn(by: -1)
        #expect(model.month.month == 2 && !model.canGoBack && model.state.value?.month.pageCount == 1)
        model.turn(by: -1)
        #expect(model.month.month == 2)
    }

    @Test("The remark is about the tag being looked at, or the month")
    func remarks() async {
        let model = PatternsViewModel(repository: MockJournalRepository([
            entry("1", .restless, tags: ["work"]), entry("2", .restless, tags: ["work"]), entry("3", .calm, tags: ["home"]),
            entry("4", .calm, tags: ["work", "rain"]), entry("6", .low, tags: ["rain"]), entry("5", .low, at: "2026-02-10T09:00:00Z")
        ]), clock: noon)
        await model.load()
        #expect(model.remark == "Work was on every restless page this month.")
        model.look(at: "work")
        #expect(model.remark == "Pages about work were mostly restless, 2 of 3.")
        model.look(at: "rain")
        #expect(model.remark == "2 pages about rain, in 2 different moods.")
        model.look(at: "home")
        #expect(model.remark == "One page about home, and it was calm.")
        model.look(at: "home")
        #expect(model.tag == nil)
        model.turn(by: -1)
        #expect(model.remark == "One page, and it was low.")
    }
}

/// A clock a test can push forward or carry abroad.
final class MovableClock: @unchecked Sendable {
    private let lock = NSLock()
    private var date: Date
    private var zone: TimeZone

    init(_ date: Date, zone: TimeZone = .gmt) { (self.date, self.zone) = (date, zone) }

    func set(_ date: Date, zone: TimeZone? = nil) {
        lock.withLock {
            self.date = date
            if let zone { self.zone = zone }
        }
    }

    var clock: JournalClock {
        JournalClock(now: { self.lock.withLock { self.date } }, timeZone: { self.lock.withLock { self.zone } })
    }
}
