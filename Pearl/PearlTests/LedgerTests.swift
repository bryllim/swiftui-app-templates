import Foundation
import Testing
@testable import Pearl

@Suite("Ledger edits")
struct LedgerTests {
    @Test("Changing this month's plan leaves last month's alone")
    func plansAreHistorical() {
        var ledger = Fixture.ledger()
        let june = MonthKey(year: 2026, month: 6)
        #expect(ledger.plan(for: june).income == Money(310_000))
        ledger.apply(.setMonth(june, income: Money(400_000), setAside: .zero))
        #expect(ledger.plan(for: Fixture.month).income == Money(310_000))
        #expect(ledger.plan(for: june.adding(months: 3)).income == Money(400_000))
    }

    @Test("Removing a category moves its spending to Everything else")
    func removeCategory() {
        var ledger = Fixture.ledger(limits: [Category.groceries.id: Money(40_000)])
        ledger.apply(.saveTransaction(Fixture.entry(.expense, 1_200)))
        ledger.apply(.removeCategory(Category.groceries.id))
        let other = CategoryStatus.all(in: ledger, month: Fixture.month).first { $0.category.isOther }
        #expect(other?.spent == Money(1_200))
        #expect(ledger.plan(for: Fixture.month).limits[Category.groceries.id] == nil)
    }

    @Test("Everything else cannot be removed, and new categories go in front of it")
    func everythingElse() {
        var ledger = Fixture.ledger()
        ledger.apply(.removeCategory(Category.otherID))
        #expect(ledger.categories.last?.isOther == true)
        ledger.apply(.saveCategory(Category(name: "Pets", symbol: "fish"), limit: Money(5_000), month: Fixture.month))
        #expect(ledger.categories.last?.isOther == true)
        #expect(ledger.categories.contains { $0.name == "Pets" })
    }

    @Test("Categories count refunds and ignore bills")
    func categoryStatus() throws {
        var ledger = Fixture.ledger(limits: [Category.groceries.id: Money(10_000)])
        ledger.apply(.saveTransaction(Fixture.entry(.expense, 12_000)))
        ledger.apply(.saveTransaction(Fixture.entry(.refund, 1_000)))
        ledger.apply(.saveTransaction(Fixture.entry(.expense, 90_000, bill: UUID())))
        let status = try #require(CategoryStatus.all(in: ledger, month: Fixture.month).first)
        #expect(status.spent == Money(11_000))
        #expect(status.isOver)
        #expect(abs(status.fill - 1.1) < 0.0001)
    }

    @Test("Changing currency keeps the figures and rounds to what it can hold")
    func relabel() {
        var ledger = Fixture.ledger(income: 286_050)
        ledger.apply(.saveTransaction(Fixture.entry(.expense, 1_250)))
        ledger.apply(.setCurrency(Currency("KWD")))
        #expect(ledger.transactions[0].amount == Money(12_500))
        ledger.apply(.setCurrency(Currency("JPY")))
        #expect(ledger.transactions[0].amount == Money(13))
        #expect(ledger.plan(for: Fixture.month).income == Money(2_861))
    }

    @Test("Bills in a month show their payment and distance")
    func billStatus() {
        var ledger = Fixture.ledger()
        let rent = Bill(name: "Rent", amount: Money(90_000), dueDay: 1)
        let gym = Bill(name: "Gym", amount: Money(3_000), dueDay: 12)
        ledger.bills = [gym, rent]
        ledger.apply(.saveTransaction(Fixture.entry(.expense, 91_000, on: Day(2026, 5, 1), bill: rent.id)))
        let bills = BillStatus.all(in: ledger, month: Fixture.month, today: Fixture.today)
        #expect(bills.map(\.bill.name) == ["Rent", "Gym"])
        #expect(bills[0].isPaid)
        #expect(bills[0].amount == Money(91_000))
        #expect(bills[1].daysAway == 1)
    }

    @Test("The first ledger makes sense on any day of the year")
    func seedIsAlwaysBelievable() {
        var day = Day(2027, 1, 1)
        while day < Day(2028, 3, 2) {
            let steady = SeedLedger.make(today: day)
            #expect(steady.transactions.allSatisfy { $0.day <= day && $0.amount > .zero })
            #expect(!steady.outlook(day).leftThisMonth.isNegative, "Overspent on \(day)")
            #expect(SeedLedger.make(today: day, scenario: .over).outlook(day).pace == .over)
            #expect(SeedLedger.make(today: day, scenario: .tight).outlook(day).pace == .low, "Not tight on \(day)")
            day = day.adding(days: 1)
        }
    }
}

@Suite("File storage")
struct FileRepositoryTests {
    private let url = URL.temporaryDirectory.appending(path: "pearl-tests/\(UUID().uuidString)/ledger.json")

    @Test("What is saved is there after a relaunch")
    func roundTrip() async throws {
        let first = FileLedgerRepository(url: url) { Fixture.ledger() }
        let entry = Fixture.entry(.expense, 480, note: "Coffee")
        try await first.apply(.saveTransaction(entry))
        try await first.apply(.setMonth(Fixture.month, income: Money(1), setAside: Money(2)))

        let relaunched = FileLedgerRepository(url: url) { Ledger.blank() }
        let ledger = try await relaunched.ledger()
        #expect(ledger.transaction(entry.id) == entry)
        #expect(ledger.plan(for: Fixture.month).setAside == Money(2))
        #expect(ledger == (try await first.ledger()))
    }

    @Test("Deletes last too")
    func deletes() async throws {
        let entry = Fixture.entry(.expense, 480)
        let first = FileLedgerRepository(url: url) { Fixture.ledger() }
        try await first.apply(.saveTransaction(entry))
        try await first.apply(.removeTransaction(entry.id))
        #expect(try await FileLedgerRepository(url: url) { Ledger.blank() }.ledger().transactions.isEmpty)
    }

    @Test("A garbled file is reported, never overwritten, and kept when starting over")
    func garbledFile() async throws {
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let garbage = Data("not a ledger".utf8)
        try garbage.write(to: url)
        let repository = FileLedgerRepository(url: url) { Fixture.ledger() }
        await #expect(throws: LoadFailure.unreadable) { try await repository.ledger() }
        await #expect(throws: LoadFailure.unreadable) {
            try await repository.apply(.setCurrency(.usd))
        }
        #expect(try Data(contentsOf: url) == garbage)

        try await repository.startOver()
        #expect(try await repository.ledger().transactions.isEmpty)
        let kept = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("ledger-unreadable") }
        #expect(try kept.map { try Data(contentsOf: $0) } == [garbage])
    }

    @Test("Listeners hear about every save")
    func updates() async throws {
        let repository = FileLedgerRepository(url: url) { Fixture.ledger() }
        var updates = await repository.updates().makeAsyncIterator()
        try await repository.apply(.setCurrency(Currency("EUR")))
        #expect(await updates.next()?.currency == Currency("EUR"))
    }
}
