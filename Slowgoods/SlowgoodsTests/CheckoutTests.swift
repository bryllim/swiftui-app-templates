import Foundation
import Testing
@testable import Slowgoods

struct CheckoutMachineTests {
    private func order() -> Order {
        Order(id: UUID(), number: 1, placedAt: Date(timeIntervalSince1970: 0), lines: [], totals: .init(), delivery: .standard, address: TestShop.address, paymentReference: "R")
    }

    @Test func theUsualWayThrough() {
        var machine = CheckoutMachine()
        let placed = order()
        #expect(machine.handle(.submitAddress(TestShop.address)) == true)
        #expect(machine.handle(.editAddress) == true)
        #expect(machine.handle(.submitAddress(TestShop.address)) == true)
        #expect(machine.handle(.pay) == true)
        #expect(machine.isPlacing)
        #expect(machine.handle(.succeed(placed)) == true)
        #expect(machine.order == placed)
    }

    @Test func aBadAddressGoesNowhere() {
        var machine = CheckoutMachine()
        #expect(machine.handle(.submitAddress(Address())) == false)
        #expect(machine.state == .address)
    }

    @Test func payingTwiceIsRefused() {
        var machine = CheckoutMachine()
        machine.handle(.submitAddress(TestShop.address))
        #expect(machine.handle(.pay) == true)
        #expect(machine.handle(.pay) == false)
        #expect(machine.handle(.editAddress) == false)
    }

    @Test func nothingMovesAPlacedOrder() {
        var machine = CheckoutMachine()
        machine.handle(.submitAddress(TestShop.address))
        machine.handle(.pay)
        machine.handle(.succeed(order()))
        let finished = machine
        for event in [CheckoutMachine.Event.pay, .editAddress, .submitAddress(TestShop.address), .fail(.offline), .restart(UUID()), .succeed(order())] {
            #expect(machine.handle(event) == false)
            #expect(machine == finished)
        }
    }

    @Test func failingKeepsTheAddressAndTheAttempt() {
        var machine = CheckoutMachine()
        let attempt = machine.attempt
        machine.handle(.submitAddress(TestShop.address))
        machine.handle(.pay)
        machine.handle(.fail(.offline))
        #expect(machine.state == .payment(TestShop.address))
        #expect(machine.fault == .offline)
        #expect(machine.handle(.pay) == true)
        #expect(machine.fault == nil)
        #expect(machine.attempt == attempt)
    }
}

/// Loses one reply. The order may have been filed first, or may never have arrived.
private actor LostReplyRepository: ShopRepository {
    private let base: LocalShopRepository
    private let files: Bool
    private var hasLostOne = false
    private(set) var calls = 0

    init(_ base: LocalShopRepository, files: Bool = true) { (self.base, self.files) = (base, files) }

    func catalogue() async throws -> Catalogue { try await base.catalogue() }
    func bag() async throws -> Bag { try await base.bag() }
    func save(_ bag: Bag) async throws { try await base.save(bag) }
    func savedItems() async throws -> [SavedItem] { try await base.savedItems() }
    func setSaved(_ isSaved: Bool, _ key: ItemKey) async throws { try await base.setSaved(isSaved, key) }
    func searches() async throws -> [String] { try await base.searches() }
    func save(searches: [String]) async throws { try await base.save(searches: searches) }
    func orders() async throws -> [Order] { try await base.orders() }
    func address() async throws -> Address? { try await base.address() }
    func order(placedBy attempt: UUID) async throws -> Order? { try await base.order(placedBy: attempt) }

    func place(_ draft: OrderDraft) async throws -> Order {
        calls += 1
        if !files, !hasLostOne {
            hasLostOne = true
            throw ShopFault.offline
        }
        let order = try await base.place(draft)
        if !hasLostOne {
            hasLostOne = true
            throw ShopFault.offline
        }
        return order
    }
}

@MainActor
struct CheckoutViewModelTests {
    private func model(_ repository: any ShopRepository, _ payment: DemoPaymentProvider = DemoPaymentProvider(pause: .zero),
                       onPlaced: @escaping @MainActor (Order) async -> Void = { _ in }) async -> CheckoutViewModel {
        let model = CheckoutViewModel(repository: repository, payment: payment, onPlaced: onPlaced)
        await model.load()
        model.address = TestShop.address
        return model
    }

    @Test func placingEmptiesTheBagTakesTheStockAndRemembersTheAddress() async throws {
        let repository = TestShop.repository(TestShop.bag((TestShop.pot, 2)))
        var told: Order?
        let model = await model(repository) { told = $0 }
        #expect(model.continueToPayment() == nil)
        await model.pay()

        let order = try #require(model.machine.order)
        #expect(told == order)
        #expect(order.totals.total == Money(major: 84, 90))
        #expect(try await repository.bag().lines.isEmpty)
        #expect(try await repository.catalogue().stock(of: TestShop.pot) == 1)
        #expect(try await repository.address() == TestShop.address)
        #expect(try await repository.orders() == [order])
    }

    @Test func twoTapsPlaceOneOrder() async throws {
        let repository = TestShop.repository(TestShop.bag((TestShop.cup, 1)))
        let model = await model(repository, DemoPaymentProvider(pause: .milliseconds(20)))
        model.continueToPayment()
        async let first: Void = model.pay()
        async let second: Void = model.pay()
        _ = await (first, second)
        #expect(try await repository.orders().count == 1)
    }

    @Test func aLostReplyDoesNotOrderTwice() async throws {
        let base = TestShop.repository(TestShop.bag((TestShop.cup, 2)))
        let repository = LostReplyRepository(base)
        let payment = DemoPaymentProvider(pause: .zero)
        let model = await model(repository, payment)
        model.continueToPayment()
        await model.pay()
        #expect(model.machine.fault == .offline)
        // The order may exist, so the money stays held.
        #expect(await payment.released.isEmpty)

        await model.pay()
        #expect(model.machine.order != nil)
        #expect(!model.isEarlierTry, "Nothing was changed, so there is nothing to explain")
        #expect(await repository.calls == 2)
        #expect(try await base.orders().count == 1)
        #expect(try await base.catalogue().stock(of: TestShop.cup) == 8)
    }

    @Test func aChangeAfterALostReplyShowsTheOrderThatWasPlaced() async throws {
        let base = TestShop.repository(TestShop.bag((TestShop.cup, 2)))
        let repository = LostReplyRepository(base), payment = DemoPaymentProvider(pause: .zero)
        let model = await model(repository, payment)
        model.continueToPayment()
        await model.pay()
        #expect(model.machine.fault == .offline)

        model.changeAddress()
        model.choose(.express)
        model.address.street = "Kade 9"
        model.continueToPayment()
        await model.pay()
        let order = try #require(model.machine.order)
        #expect(model.isEarlierTry)
        #expect(order.delivery == .standard)
        #expect(order.address == TestShop.address)
        #expect(try await base.orders() == [order])
        #expect(await repository.calls == 1, "The changed order is not sent as well")
        #expect(await payment.released.isEmpty)
        await model.settled()
        #expect(try await base.bag().lines.isEmpty, "Choosing delivery again must not refill the bag")
        #expect(try await base.catalogue().stock(of: TestShop.cup) == 8)
    }

    @Test func aChangeAfterATryThatNeverArrivedIsANewOrder() async throws {
        let base = TestShop.repository(TestShop.bag((TestShop.cup, 2)))
        let repository = LostReplyRepository(base, files: false), payment = DemoPaymentProvider(pause: .zero)
        let model = await model(repository, payment)
        model.continueToPayment()
        await model.pay()
        let first = model.machine.attempt

        model.changeAddress()
        model.choose(.express)
        model.continueToPayment()
        await model.pay()
        let order = try #require(model.machine.order)
        #expect(!model.isEarlierTry)
        #expect(order.delivery == .express)
        #expect(model.machine.attempt != first)
        #expect(await payment.released.count == 1, "The first hold was for another sum")
        #expect(try await base.orders() == [order])
    }

    @Test func aChangeWaitsUntilTheShopCanSayWhatHappened() async throws {
        let base = TestShop.repository(TestShop.bag((TestShop.cup, 1)))
        let line = ScenarioRepository(LostReplyRepository(base), scenario: .normal), payment = DemoPaymentProvider(pause: .zero)
        let model = await model(line, payment)
        model.continueToPayment()
        await model.pay()
        model.changeAddress()
        model.choose(.express)
        model.continueToPayment()
        await line.become(.failing(.offline))
        await model.pay()
        #expect(model.machine.fault == .offline)
        #expect(await payment.released.isEmpty)
        await line.become(.normal)
        await model.pay()
        #expect(model.isEarlierTry)
        #expect(try await base.orders().count == 1)
    }

    @Test func deliveryChosenHereIsPaidForAndRemembered() async throws {
        let repository = TestShop.repository(TestShop.bag((TestShop.cup, 1)))
        let model = await model(repository)
        model.choose(.express)
        #expect(model.state.value?.totals.total == Money(major: 24, 50))
        await model.settled()
        #expect(try await repository.bag().delivery == .express)
        model.continueToPayment()
        model.choose(.collect)
        #expect(model.state.value?.delivery == .express, "Settled once the review has begun")
        await model.pay()
        #expect(model.machine.order?.delivery == .express)
        #expect(try await repository.bag().lines.isEmpty)
    }

    @Test func aDeclineChargesNothingAndCanBeRetried() async throws {
        let repository = TestShop.repository(TestShop.bag((TestShop.cup, 1)))
        let model = await model(repository)
        model.continueToPayment()
        model.demoOutcome = .decline
        await model.pay()
        #expect(model.machine.fault == .paymentDeclined)
        #expect(try await repository.orders().isEmpty)
        #expect(try await repository.bag().count == 1)

        model.demoOutcome = .approve
        await model.pay()
        #expect(model.machine.order != nil)
    }

    @Test func sellingOutWhilePayingGivesTheMoneyBack() async throws {
        let repository = TestShop.repository(TestShop.bag((TestShop.pot, 1)), potStock: 1)
        let payment = DemoPaymentProvider(pause: .zero)
        let model = await model(repository, payment)
        model.continueToPayment()
        // Someone else gets there first.
        _ = try await repository.place(OrderDraft(attempt: UUID(), bag: TestShop.bag((TestShop.pot, 1)), address: TestShop.address, paymentReference: "X"))
        await model.pay()
        #expect(model.machine.fault == .soldOut(["Pot"]))
        #expect(await payment.released.count == 1)
        #expect(try await repository.orders().count == 1)
    }

    @Test func complaintsWaitUntilAFieldIsLeftAndGoWhenFixed() async {
        let model = await model(TestShop.repository(TestShop.bag((TestShop.cup, 1))))
        model.address = Address()
        model.left(.email)
        #expect(model.problems.isEmpty)
        model.address.email = "ada@"
        #expect(model.problems.isEmpty)
        model.left(.email)
        #expect(model.problems[.email] != nil)
        model.address.email = "ada@example.com"
        #expect(model.problems[.email] == nil)
        #expect(model.continueToPayment() == .name)
        #expect(model.problems.count == 4)
    }

    @Test func aKnownAddressIsFilledInButNeverOverwritesTyping() async throws {
        var file = ShopFile()
        file.address = TestShop.address
        file.bag = TestShop.bag((TestShop.cup, 1))
        let repository = LocalShopRepository(storage: .memory, catalogue: TestShop.catalogue(), firstLaunch: file)
        let model = CheckoutViewModel(repository: repository, payment: DemoPaymentProvider(pause: .zero))
        await model.load()
        #expect(model.address == TestShop.address)
        model.address.name = "Grace"
        await model.load()
        #expect(model.address.name == "Grace")
    }
}
