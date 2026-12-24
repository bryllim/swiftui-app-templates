import Testing
@testable import Slowgoods

struct MoneyTests {
    @Test(arguments: [(1, 1000, 0), (5, 1000, 1), (14, 1000, 1), (15, 1000, 2), (1999, 1000, 200), (-15, 1000, -2)])
    func sharesRoundHalfUp(minor: Int, points: Int, expected: Int) {
        #expect(Money(minor: minor).share(basisPoints: points) == Money(minor: expected))
    }

    @Test func taxInsideAPriceIsTwentyOneOfOneHundredAndTwentyOne() {
        #expect(Money(major: 121).taxIncluded(basisPoints: 2100) == Money(major: 21))
        #expect(Money(major: 100).taxIncluded(basisPoints: 2100) == Money(minor: 1736))
        #expect(Money.zero.taxIncluded(basisPoints: 2100) == .zero)
    }

    @Test func addingManySmallPricesLosesNothing() {
        let sum = (0..<1000).reduce(Money.zero) { total, _ in total + Money(minor: 10) }
        #expect(sum == Money(major: 100))
    }

    @Test func tagsDropCentsOnlyWhenThereAreNone() {
        #expect(!Money(major: 12).tag.contains("00"))
        #expect(Money(major: 12, 50).tag.contains("50"))
        #expect(Money(major: 12).exact.contains("00"))
    }
}

struct PricingTests {
    private let pricing = Pricing.standard

    @Test func anEmptyBagCostsNothing() {
        #expect(pricing.totals(lines: [], delivery: .express, code: "SLOWLY") == Pricing.Totals())
    }

    @Test func goodsPlusDeliveryIsTheTotalAndTaxIsInsideIt() {
        let totals = pricing.totals(lines: [(Money(major: 32), 2), (Money(major: 16, 50), 1)], delivery: .standard, code: nil)
        #expect(totals.goods == Money(major: 80, 50))
        #expect(totals.delivery == Money(major: 4, 90))
        #expect(totals.total == Money(major: 85, 40))
        #expect(totals.tax == Money(major: 14, 82))
        #expect(totals.taxIsIncluded)
        #expect(totals.untilFreeDelivery == Money(major: 9, 50))
    }

    @Test(arguments: [(8999, 490, 1 as Int?), (9000, 0, nil), (9001, 0, nil)])
    func standardDeliveryIsFreeFromTheThreshold(goods: Int, delivery: Int, short: Int?) {
        let totals = pricing.totals(lines: [(Money(minor: goods), 1)], delivery: .standard, code: nil)
        #expect(totals.delivery == Money(minor: delivery))
        #expect(totals.untilFreeDelivery == short.map { Money(minor: $0) })
    }

    @Test func onlyStandardDeliveryGoesFree() {
        let express = pricing.totals(lines: [(Money(major: 500), 1)], delivery: .express, code: nil)
        #expect(express.delivery == Money(major: 12))
        #expect(express.untilFreeDelivery == nil)
        #expect(pricing.totals(lines: [(Money(major: 5), 1)], delivery: .collect, code: nil).delivery == .zero)
    }

    @Test func aCodeNeverCostsYouFreeDelivery() {
        // 95 less 10% is 85.50, under the threshold, but the goods had already earned it.
        let totals = pricing.totals(lines: [(Money(major: 95), 1)], delivery: .standard, code: "SLOWLY")
        #expect(totals.discount == Money(major: 9, 50))
        #expect(totals.delivery == .zero)
        #expect(totals.total == Money(major: 85, 50))
    }

    @Test func codesForgiveCaseAndSpaces() {
        #expect(pricing.check("  slowly ", goods: Money(major: 50)) == .applied(.slowly, Money(major: 5)))
        #expect(pricing.check("hurry", goods: Money(major: 50)) == .unknown("HURRY"))
        #expect(pricing.check("   ", goods: Money(major: 50)) == .none)
        #expect(pricing.check(nil, goods: Money(major: 50)) == .none)
    }

    @Test func aCodeWithAMinimumSaysHowMuchIsMissing() {
        #expect(pricing.check("FIRSTPOT", goods: Money(major: 32)) == .needs(.firstPot, Money(major: 8)))
        #expect(pricing.check("FIRSTPOT", goods: Money(major: 40)) == .applied(.firstPot, Money(major: 5)))
        #expect(pricing.totals(lines: [(Money(major: 32), 1)], delivery: .collect, code: "FIRSTPOT").discount == .zero)
    }

    @Test func aDiscountCannotExceedTheGoods() {
        var generous = Pricing()
        generous.codes = [DiscountCode(id: "ALL", kind: .amount(Money(major: 100)))]
        let totals = generous.totals(lines: [(Money(major: 10), 1)], delivery: .collect, code: "ALL")
        #expect(totals.discount == Money(major: 10))
        #expect(totals.total == .zero)
    }

    @Test func taxCanBeAddedAtTheEndInstead() {
        var american = Pricing()
        american.tax = .added(basisPoints: 825)
        let totals = american.totals(lines: [(Money(major: 40), 1)], delivery: .express, code: nil)
        #expect(totals.tax == Money(major: 4, 29))
        #expect(totals.total == Money(major: 56, 29))
        #expect(!totals.taxIsIncluded)
    }
}

struct BagTests {
    @Test func addingStopsAtStock() {
        var bag = Bag()
        #expect(bag.add(TestShop.pot, stock: 2) == .added)
        #expect(bag.add(TestShop.pot, stock: 2) == .added)
        #expect(bag.add(TestShop.pot, stock: 2) == .atLimit(2))
        #expect(bag.count == 2)
        #expect(bag.lines.count == 1)
    }

    @Test func addingStopsAtFourHoweverManyThereAre() {
        var bag = Bag()
        for _ in 0..<4 { #expect(bag.add(TestShop.cup, stock: 50) == .added) }
        #expect(bag.add(TestShop.cup, stock: 50) == .atLimit(4))
    }

    @Test(arguments: [0, -1]) func soldOutThingsCannotBeAdded(stock: Int) {
        var bag = Bag()
        #expect(bag.add(TestShop.pot, stock: stock) == .soldOut)
        #expect(bag.lines.isEmpty)
    }

    @Test func quantitiesAreClampedAndZeroRemoves() {
        var bag = TestShop.bag((TestShop.cup, 1))
        bag.setQuantity(9, of: TestShop.cup, stock: 3)
        #expect(bag.quantity(of: TestShop.cup) == 3)
        bag.setQuantity(0, of: TestShop.cup, stock: 3)
        #expect(bag.lines.isEmpty)
    }

    @Test func twoFinishesOfOneThingAreTwoLines() {
        var bag = Bag()
        _ = bag.add(TestShop.pot, stock: 1)
        _ = bag.add(TestShop.potGreen, stock: 1)
        #expect(bag.lines.count == 2)
    }

    @Test func reconcilingReportsEveryChange() {
        var bag = TestShop.bag((TestShop.pot, 3), (TestShop.cup, 2), (TestShop.potGreen, 1))
        let stock = [TestShop.pot: 1, TestShop.cup: 9, TestShop.potGreen: 0]
        let changes = bag.reconcile { stock[$0] ?? 0 }
        #expect(changes == [.init(key: TestShop.pot, from: 3, to: 1), .init(key: TestShop.potGreen, from: 1, to: 0)])
        #expect(bag == TestShop.bag((TestShop.pot, 1), (TestShop.cup, 2)))
        let again = bag.reconcile { stock[$0] ?? 0 }
        #expect(again.isEmpty)
    }
}
