import Foundation
import Testing
@testable import Pearl

@MainActor
@Suite("Screen states")
struct ScreenModelTests {
    private let seeded = SeedLedger.make(today: Fixture.today)

    private func isEmpty<Value>(_ state: LoadState<Value>) -> Bool {
        if case .empty = state { true } else { false }
    }

    /// Runs one screen model through every state it can reach.
    private func check(_ make: (any LedgerRepository) -> some LedgerScreenModel) async {
        #expect(make(MockLedgerRepository(seeded)).state.isLoading)

        let loaded = make(MockLedgerRepository(seeded))
        await loaded.load()
        #expect(loaded.state.value != nil)

        let empty = make(MockLedgerRepository(.blank()))
        await empty.load()
        #expect(isEmpty(empty.state))

        let failing = make(MockLedgerRepository(seeded, behaviour: .failing(.unavailable, times: 2)))
        await failing.load()
        #expect(failing.state.failure == .unavailable)
        await failing.load()
        #expect(failing.state.failure == .unavailable)
        await failing.load()
        #expect(failing.state.value != nil)

        let garbled = make(MockLedgerRepository(seeded, behaviour: .failing(.unreadable, times: 9)))
        await garbled.load()
        #expect(garbled.state.failure == .unreadable)
        await garbled.startOver()
        #expect(isEmpty(garbled.state))
    }

    @Test func home() async { await check { HomeViewModel(repository: $0, clock: Fixture.clock) } }
    @Test func month() async { await check { MonthViewModel(repository: $0, clock: Fixture.clock) } }
    @Test func budgets() async { await check { BudgetsViewModel(repository: $0, clock: Fixture.clock) } }
    @Test func activity() async { await check { ActivityViewModel(repository: $0, clock: Fixture.clock) } }

    @Test("A stalled load stays loading")
    func stalled() async {
        let model = HomeViewModel(repository: MockLedgerRepository(seeded, behaviour: .stalled), clock: Fixture.clock)
        let load = Task { await model.load() }
        await Task.yield()
        #expect(model.state.isLoading)
        load.cancel()
        await load.value
        #expect(model.state.isLoading)
    }

    @Test("An open screen follows edits made elsewhere")
    func follows() async throws {
        let repository = MockLedgerRepository(seeded)
        let model = HomeViewModel(repository: repository, clock: Fixture.clock)
        let run = Task { await model.run() }
        defer { run.cancel() }
        while model.state.value == nil { await Task.yield() }
        let before = try #require(model.state.value).outlook.leftToday
        try await repository.apply(.saveTransaction(Fixture.entry(.expense, 100)))
        while model.state.value?.outlook.leftToday == before { await Task.yield() }
        #expect(model.state.value?.outlook.leftToday == before - Money(100))
    }

    // MARK: Month

    @Test("Months stop at the first entry and at today")
    func months() async {
        let model = MonthViewModel(repository: MockLedgerRepository(seeded), clock: Fixture.clock)
        await model.load()
        #expect(!model.canGoForward)
        model.goBack()
        #expect(model.month == MonthKey(year: 2026, month: 4))
        #expect(model.selectedDay == Day(2026, 4, 30))
        model.goBack()
        #expect(!model.canGoBack)
        model.goBack()
        #expect(model.month == MonthKey(year: 2026, month: 3))
    }

    @Test("Reading stays inside the days that have happened")
    func scrubbing() async {
        let model = MonthViewModel(repository: MockLedgerRepository(seeded), clock: Fixture.clock)
        await model.load()
        model.select(Day(2026, 5, 29))
        #expect(model.selectedDay == Fixture.today)
        model.step(-40)
        #expect(model.selectedDay == Day(2026, 5, 1))
    }

    @Test("Marking a bill paid and unpaid round-trips")
    func payBill() async throws {
        let model = MonthViewModel(repository: MockLedgerRepository(seeded), clock: Fixture.clock)
        await model.load()
        let due = try #require(model.state.value?.bills.first { !$0.isPaid })
        await model.togglePaid(due)
        await model.load()
        let paid = try #require(model.state.value?.bills.first { $0.id == due.id })
        #expect(paid.isPaid)
        await model.togglePaid(paid)
        await model.load()
        #expect(model.state.value?.bills.first { $0.id == due.id }?.isPaid == false)
    }

    // MARK: Activity

    @Test("What is added today goes above the sample entries, however early in the day and wherever it is", arguments: [
        "Asia/Manila", "Pacific/Kiritimati", "Pacific/Pago_Pago", "GMT"
    ])
    func newestFirst(zone: String) async throws {
        let zone = try #require(TimeZone(identifier: zone))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let early = try #require(calendar.date(from: DateComponents(year: 2026, month: 5, day: 11, hour: 0, minute: 1)))
        let clock = AppClock(now: { early }, timeZone: { zone })
        #expect(clock.today == Fixture.today)
        let repository = MockLedgerRepository(seeded)
        let editor = TransactionEditorViewModel(repository: repository, clock: clock)
        await editor.load()
        editor.entry.press(.digit(5))
        editor.note = "Newest"
        #expect(await editor.save())
        let ledger = try await repository.ledger()
        #expect(TransactionItem.items(ledger.transactions, in: ledger).first?.title == "Newest")
    }

    @Test("Search looks at notes, categories and amounts")
    func search() async throws {
        let model = ActivityViewModel(repository: MockLedgerRepository(seeded), clock: Fixture.clock)
        await model.load()
        let everything = try #require(model.state.value?.matchCount)
        #expect(everything == seeded.transactions.count)
        model.query = "  winter BOOTS "
        #expect(model.state.value?.matchCount == 3)
        model.query = "129.00"
        #expect(model.state.value?.matchCount == 1)
        model.query = "submarine"
        #expect(model.state.value?.months.isEmpty == true)
        model.clearSearch()
        #expect(model.state.value?.matchCount == everything)
        model.filter = .refunds
        #expect(model.state.value?.months.flatMap(\.days).flatMap(\.items).allSatisfy { $0.transaction.kind == .refund } == true)
    }

    @Test("Entries are grouped by day, newest first")
    func grouping() async throws {
        let model = ActivityViewModel(repository: MockLedgerRepository(seeded), clock: Fixture.clock)
        await model.load()
        let days = try #require(model.state.value).months.flatMap(\.days).map(\.day)
        #expect(days == days.sorted(by: >))
        #expect(Set(days).count == days.count)
    }

    @Test("A delete can be undone")
    func undo() async throws {
        let repository = MockLedgerRepository(seeded)
        let model = ActivityViewModel(repository: repository, clock: Fixture.clock)
        let notices = NoticeViewModel(repository: repository)
        await model.load()
        let item = try #require(model.state.value?.months.first?.days.first?.items.first)
        let removed = try #require(await model.delete(item))
        #expect(try await repository.ledger().transaction(item.id) == nil)
        notices.offerUndo(of: removed)
        #expect(notices.notice?.text == "deleted")
        await notices.undo()
        #expect(try await repository.ledger().transaction(item.id) == item.transaction)
        #expect(notices.notice == nil)
    }

    @Test("A failed delete says so and removes nothing")
    func failedDelete() async throws {
        let model = ActivityViewModel(repository: MockLedgerRepository(seeded, failsSaves: true), clock: Fixture.clock)
        await model.load()
        let item = try #require(model.state.value?.months.first?.days.first?.items.first)
        #expect(await model.delete(item) == nil)
        #expect(model.actionFailed)
    }
}
