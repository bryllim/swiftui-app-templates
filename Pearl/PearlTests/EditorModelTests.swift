import Foundation
import Testing
@testable import Pearl

@MainActor
@Suite("Forms")
struct EditorModelTests {
    private let seeded = SeedLedger.make(today: Fixture.today)

    @Test("A typed entry is saved with its category, note and date")
    func add() async throws {
        let repository = MockLedgerRepository(Fixture.ledger())
        let model = TransactionEditorViewModel(repository: repository, clock: Fixture.clock)
        await model.load()
        #expect(!model.canSave)
        for key in [AmountEntry.Key.digit(4), .decimal, .digit(8)] { model.entry.press(key) }
        model.categoryID = Category.eatingOut.id
        model.note = " Coffee "
        model.day = Day(2026, 5, 10)
        #expect(await model.save())
        let saved = try #require(try await repository.ledger().transactions.first)
        #expect(saved.amount == Money(480))
        #expect(saved.note == "Coffee")
        #expect(saved.day == Day(2026, 5, 10))
        #expect(saved.categoryID == Category.eatingOut.id)
    }

    @Test("No category means Everything else, and income has none")
    func defaultCategory() async throws {
        let repository = MockLedgerRepository(Fixture.ledger())
        for kind in [Transaction.Kind.expense, .income] {
            let model = TransactionEditorViewModel(repository: repository, clock: Fixture.clock)
            await model.load()
            model.kind = kind
            model.entry.press(.digit(5))
            #expect(await model.save())
        }
        let saved = try await repository.ledger().transactions
        #expect(saved.map(\.categoryID) == [Category.otherID, nil])
    }

    @Test("The forecast matches what the number becomes")
    func forecast() async throws {
        let repository = MockLedgerRepository(Fixture.ledger())
        let model = TransactionEditorViewModel(repository: repository, clock: Fixture.clock)
        await model.load()
        #expect(model.forecast == nil)
        model.entry.press(.digit(9))
        #expect(await model.save())
        #expect(model.forecast == .leavesToday(try await repository.ledger().outlook().leftToday))
        model.entry = AmountEntry(currency: .usd, amount: Money(20_000))
        guard case .pastToday = model.forecast else { return #expect(Bool(false), "Expected past today") }
        model.entry = AmountEntry(currency: .usd, amount: Money(400_000))
        #expect(model.forecast == .monthOver(Money(90_000)))
        model.day = Day(2026, 4, 30)
        #expect(model.forecast == nil)
    }

    @Test("Editing keeps identity, and editing something removed is empty")
    func edit() async throws {
        let entry = Fixture.entry(.expense, 480, note: "Coffee")
        let repository = MockLedgerRepository(Fixture.ledger().applying(.saveTransaction(entry)))
        let model = TransactionEditorViewModel(repository: repository, clock: Fixture.clock, editing: entry.id)
        await model.load()
        #expect(model.entry.total == Money(480))
        model.entry = AmountEntry(currency: .usd, amount: Money(520))
        #expect(await model.save())
        #expect(try await repository.ledger().transactions.map(\.id) == [entry.id])
        #expect(try await repository.ledger().transactions.first?.amount == Money(520))
        #expect(await model.delete() != nil)

        let late = TransactionEditorViewModel(repository: repository, clock: Fixture.clock, editing: entry.id)
        await late.load()
        #expect(late.state == .empty)
    }

    @Test("A failed save keeps the form and can be retried")
    func failedSave() async {
        let repository = MockLedgerRepository(Fixture.ledger(), failsSaves: true)
        let model = TransactionEditorViewModel(repository: repository, clock: Fixture.clock)
        await model.load()
        model.entry.press(.digit(7))
        #expect(await !model.save())
        #expect(model.saveFailed)
        #expect(model.entry.total == Money(700))
        await repository.setFailsSaves(false)
        #expect(await model.save())
        #expect(!model.saveFailed)
    }

    @Test("A quick second tap does not save twice")
    func doubleTap() async throws {
        let repository = MockLedgerRepository(Fixture.ledger())
        let model = TransactionEditorViewModel(repository: repository, clock: Fixture.clock)
        await model.load()
        model.entry.press(.digit(7))
        async let first = model.save()
        async let second = model.save()
        #expect(await [first, second].count(where: { $0 }) == 1)
        #expect(await !model.save())
        #expect(try await repository.ledger().transactions.count == 1)
    }

    @Test("Usual purchases are offered at their latest price")
    func repeats() async throws {
        let model = TransactionEditorViewModel(repository: MockLedgerRepository(seeded), clock: Fixture.clock)
        await model.load()
        let coffee = try #require(model.state.value?.repeats.first)
        #expect(coffee.note == "Coffee, Pilot Lane")
        model.use(coffee)
        #expect(model.entry.total == Money(480))
        #expect(model.categoryID == Category.eatingOut.id)
    }

    @Test("A category's limit is saved for this month only")
    func category() async throws {
        let repository = MockLedgerRepository(seeded)
        let model = CategoryEditorViewModel(repository: repository, clock: Fixture.clock, editing: Category.groceries.id)
        await model.load()
        #expect(model.entry.total == Money(44_000))
        model.entry = AmountEntry(currency: .usd, amount: Money(50_000))
        #expect(await model.save())
        let ledger = try await repository.ledger()
        #expect(ledger.plan(for: Fixture.month).limits[Category.groceries.id] == Money(50_000))
        #expect(ledger.plan(for: Fixture.month.adding(months: -1)).limits[Category.groceries.id] == Money(44_000))
    }

    @Test("A bill can be saved as already paid, then unpaid")
    func bill() async throws {
        let repository = MockLedgerRepository(Fixture.ledger())
        let model = BillEditorViewModel(repository: repository, clock: Fixture.clock)
        await model.load()
        model.name = "Phone"
        model.entry = AmountEntry(currency: .usd, amount: Money(2_800))
        model.dueDay = 5
        model.isPaid = true
        #expect(await model.save())
        let saved = try await repository.ledger()
        let bill = try #require(saved.bills.first)
        #expect(saved.payment(of: bill, in: Fixture.month)?.day == Day(2026, 5, 5))

        let editor = BillEditorViewModel(repository: repository, clock: Fixture.clock, editing: bill.id)
        await editor.load()
        #expect(editor.isPaid)
        editor.isPaid = false
        #expect(await editor.save())
        #expect(try await repository.ledger().transactions.isEmpty)
    }

    @Test("A goal cannot give back more than it holds")
    func savings() async throws {
        let goal = Goal(name: "Bike", target: Money(38_000), movements: [.init(amount: Money(5_000), day: Day(2026, 4, 2))])
        var ledger = Fixture.ledger(setAside: 3_000)
        ledger.goals = [goal]
        let repository = MockLedgerRepository(ledger)
        let model = SavingsViewModel(repository: repository, clock: Fixture.clock, goalID: goal.id)
        await model.load()
        model.entry = AmountEntry(currency: .usd, amount: Money(6_000))
        #expect(model.fromEveryday == Money(3_000))
        model.begin(.takeOut)
        model.entry = AmountEntry(currency: .usd, amount: Money(6_000))
        #expect(model.isTakingTooMuch)
        #expect(!model.canSave)
        model.entry = AmountEntry(currency: .usd, amount: Money(2_000))
        #expect(await model.save())
        #expect(try await repository.ledger().goals[0].saved == Money(3_000))
    }

    @Test("The deposit that reaches the target finishes the goal, once")
    func finishedGoal() async throws {
        let goal = Goal(name: "Bike", target: Money(8_000), movements: [.init(amount: Money(2_000), day: Day(2026, 4, 2))])
        var ledger = Fixture.ledger(setAside: 3_000)
        ledger.goals = [goal]
        let model = SavingsViewModel(repository: MockLedgerRepository(ledger), clock: Fixture.clock, goalID: goal.id)
        await model.load()
        #expect(model.stage == .looking)
        #expect(model.nextProgress == 0.25)
        model.begin(.putIn)
        for key in [AmountEntry.Key.digit(2), .digit(0)] { model.entry.press(key) }
        #expect(model.nextProgress == 0.5)
        #expect(await model.save())
        #expect(model.stage == .looking)
        model.begin(.putIn)
        for key in [AmountEntry.Key.digit(4), .digit(0)] { model.entry.press(key) }
        #expect(await model.save())
        #expect(model.stage == .finished)
        model.begin(.putIn)
        model.entry.press(.digit(5))
        #expect(await model.save())
        #expect(model.stage == .looking)
    }

    @Test("A category opens to be read, a new one to be filled in")
    func categoryStage() async {
        let repository = MockLedgerRepository(Fixture.ledger())
        let existing = CategoryEditorViewModel(repository: repository, clock: Fixture.clock, editing: Category.groceries.id)
        let new = CategoryEditorViewModel(repository: repository, clock: Fixture.clock, editing: nil)
        await existing.load()
        await new.load()
        #expect(!existing.isChanging)
        #expect(new.isChanging)
    }

    @Test("The plan previews an even day and changes currency without converting")
    func plan() async throws {
        let repository = MockLedgerRepository(Fixture.ledger())
        let model = PlanEditorViewModel(repository: repository, clock: Fixture.clock)
        await model.load()
        #expect(model.evenDay == Money(10_000))
        model.field = .setAside
        for key in [AmountEntry.Key.digit(3), .digit(1), .digit(0)] { model.press(key) }
        #expect(model.evenDay == Money(9_000))
        model.choose(Currency("JPY"))
        #expect(model.evenDay == nil)
        #expect(await model.save())
        let saved = try await repository.ledger()
        #expect(saved.currency == Currency("JPY"))
        #expect(saved.plan(for: Fixture.month).income == Money(3_100))
        #expect(saved.plan(for: Fixture.month).setAside == Money(310))
    }
}
