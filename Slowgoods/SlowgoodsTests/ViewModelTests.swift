import Foundation
import Testing
@testable import Slowgoods

@MainActor
struct BagViewModelTests {
    private func loaded(_ bag: Bag, potStock: Int = 3) async -> (BagViewModel, ScenarioRepository) {
        let repository = ScenarioRepository(TestShop.repository(bag, potStock: potStock), scenario: .normal)
        let model = BagViewModel(repository: repository)
        await model.load()
        return (model, repository)
    }

    @Test func changesShowAtOnceAndAreSaved() async throws {
        let (model, repository) = await loaded(TestShop.bag((TestShop.cup, 1)))
        let line = try #require(model.state.value?.lines.first)
        model.setQuantity(3, of: line)
        #expect(model.count == 3)
        #expect(model.state.value?.totals.goods == Money(major: 37, 50))
        await model.settled()
        #expect(try await repository.bag().count == 3)
    }

    @Test func removingTheLastThingEmptiesTheBagAndUndoRestoresIt() async throws {
        let (model, repository) = await loaded(TestShop.bag((TestShop.cup, 2)))
        model.remove(try #require(model.state.value?.lines.first))
        #expect(model.state.isEmpty)
        model.undoRemove()
        #expect(model.count == 2)
        #expect(model.removed == nil)
        await model.settled()
        #expect(try await repository.bag().count == 2)
    }

    @Test func undoPutsALineBackWhereItWas() async throws {
        let (model, _) = await loaded(TestShop.bag((TestShop.pot, 1), (TestShop.cup, 2)))
        model.remove(try #require(model.state.value?.lines.first))
        model.undoRemove()
        #expect(model.state.value?.lines.map(\.key) == [TestShop.pot, TestShop.cup])
    }

    @Test func aFailedSavePutsTheBagBack() async throws {
        let (model, repository) = await loaded(TestShop.bag((TestShop.cup, 1)))
        await repository.become(.failing(.storage))
        model.setQuantity(4, of: try #require(model.state.value?.lines.first))
        #expect(model.count == 4)
        await model.settled()
        #expect(model.count == 1)
        #expect(model.saveFault == .storage)
    }

    @Test func aStoredBagIsCutBackToStockAndSaysSo() async throws {
        let (model, repository) = await loaded(TestShop.bag((TestShop.pot, 3), (TestShop.potGreen, 1)), potStock: 1)
        #expect(model.count == 1)
        #expect(model.adjustments.count == 2)
        await model.settled()
        #expect(try await repository.bag() == TestShop.bag((TestShop.pot, 1)))
    }

    @Test func addingBeforeLoadingLoadsFirst() async throws {
        let model = BagViewModel(repository: TestShop.repository(TestShop.bag((TestShop.cup, 1))))
        #expect(await model.add(TestShop.pot) == .added)
        #expect(model.count == 2)
    }

    @Test func addingToALoadedBagShowsBeforeAnythingIsAwaited() async throws {
        let (model, repository) = await loaded(TestShop.bag((TestShop.cup, 1)))
        #expect(model.addNow(TestShop.cup) == .added)
        #expect(model.count == 2)
        await model.settled()
        #expect(try await repository.bag().count == 2)
    }

    @Test func addingAtOnceNeedsALoadedBag() {
        #expect(BagViewModel(repository: TestShop.repository()).addNow(TestShop.cup) == nil)
    }

    @Test func addingWhenTheBagCannotBeReachedIsNotCalledSoldOut() async {
        let repository = ScenarioRepository(TestShop.repository(), scenario: .failing(.offline))
        #expect(await BagViewModel(repository: repository).add(TestShop.cup) == nil)
    }

    @Test func reloadingStraightAfterAChangeKeepsTheChange() async throws {
        let (model, _) = await loaded(TestShop.bag((TestShop.cup, 1)))
        model.setQuantity(2, of: try #require(model.state.value?.lines.first))
        await model.load()
        #expect(model.count == 2)
    }

    @Test func aCodeChangesTheTotals() async {
        let (model, _) = await loaded(TestShop.bag((TestShop.pot, 1)))
        model.apply(code: " slowly ")
        #expect(model.state.value?.totals.total == Money(major: 40, 90))
        model.apply(code: "")
        #expect(model.state.value?.totals.total == Money(major: 44, 90))
    }
}

@MainActor
struct ProductViewModelTests {
    private func model(_ key: ItemKey, potStock: Int = 1) async -> (ProductViewModel, BagViewModel) {
        let repository = TestShop.repository(potStock: potStock)
        let bag = BagViewModel(repository: repository)
        await bag.load()
        let model = ProductViewModel(key: key, repository: repository, bag: bag, saved: SavedViewModel(repository: repository))
        await model.load()
        return (model, bag)
    }

    @Test func theButtonFollowsStock() async {
        let (model, bag) = await model(TestShop.pot)
        #expect(model.offer == .add)
        #expect(await model.add() == .added)
        #expect(model.offer == .limitReached(1))
        guard case .refused = await model.add() else { Issue.record("a second should be refused"); return }
        #expect(bag.count == 1)
    }

    @Test func aBagThatHasNotLoadedIsNotAnEmptyOne() async {
        let bag = BagViewModel(repository: ScenarioRepository(TestShop.repository(), scenario: .failing(.offline)))
        #expect(bag.count == nil)
        await bag.load()
        #expect(bag.count == nil)
        #expect(BagWord.spoken(bag.count) == "Bag")
        let empty = BagViewModel(repository: TestShop.repository())
        await empty.load()
        #expect(empty.count == 0)
    }

    @Test func aSoldOutFinishCanBeSeenButNotBought() async {
        let (model, _) = await model(TestShop.potGreen)
        #expect(model.selection?.id == "green")
        #expect(model.offer == .soldOut)
    }

    @Test func anUnknownFinishFallsBackToOneInStock() async {
        let (model, _) = await model(ItemKey(productID: "pot", variantID: "tartan"))
        #expect(model.selection?.id == "blue")
    }

    @Test func aProductThatHasGoneIsEmpty() async {
        let (model, _) = await model(ItemKey(productID: "kettle", variantID: ""))
        #expect(model.state.isEmpty)
    }

    @Test func savingToggles() async {
        let (model, _) = await model(TestShop.pot)
        await model.toggleSaved()
        #expect(model.isSaved)
        await model.toggleSaved()
        #expect(!model.isSaved)
    }
}

@MainActor
struct SavedViewModelTests {
    @Test func aFailedSaveUndoesTheMark() async {
        let repository = ScenarioRepository(TestShop.repository(), scenario: .normal)
        let model = SavedViewModel(repository: repository)
        await model.load()
        await repository.become(.failing(.storage))
        await model.toggle(TestShop.pot)
        #expect(!model.isSaved("pot"))
        #expect(model.saveFault == .storage)
    }
}

@MainActor
struct OrderViewModelTests {
    private func model() async throws -> OrderViewModel {
        let calendar = TestCalendar.gregorian()
        let placed = TestCalendar.date(2026, 11, 30, 9)
        let repository = LocalShopRepository(storage: .memory, catalogue: TestShop.catalogue(), now: { placed })
        _ = try await repository.place(OrderDraft(attempt: UUID(), bag: TestShop.bag((TestShop.cup, 1)), address: TestShop.address, paymentReference: "R"))
        let model = OrderViewModel(orderID: nil, repository: repository, calendar: calendar, now: { TestCalendar.date(2026, 12, 3) })
        await model.load()
        return model
    }

    @Test func draggingLooksAheadAndLettingGoReturns() async throws {
        let model = try await model()
        #expect(model.shown?.stage == .onTheWay)
        #expect(!model.look(at: 0.6))
        #expect(model.look(at: 0.9))
        #expect(model.shown?.stage == .nearby)
        #expect(model.shown?.isFuture == true)
        _ = model.look(at: 4)
        #expect(model.scrub == 1)
        model.letGo()
        #expect(model.shown?.stage == .onTheWay)
    }

    @Test func ordersSplitIntoOnTheWayAndArrived() async throws {
        let model = OrdersViewModel(repository: LocalShopRepository(storage: .memory, firstLaunch: .seeded()))
        await model.load()
        let orders = try #require(model.state.value)
        #expect(orders.past.map(\.order.number) == [1142, 1069])
        #expect(orders.active.count + orders.past.count == 3)
    }
}

@MainActor
struct SearchViewModelTests {
    @Test func wordsMatchAnywhereWithoutAccents() async throws {
        let model = SearchViewModel(repository: LocalShopRepository(storage: .memory))
        await model.load()
        model.filter.text = "TAMAS vase"
        #expect(model.state.value?.map(\.id) == ["pebble"])
        model.filter.text = "umbrella"
        #expect(model.state.isEmpty)
        model.startOver()
        #expect(model.state.value?.count == 24)
    }

    @Test func typingWhileLoadingDoesNotFlashNothingFound() {
        let model = SearchViewModel(repository: TestShop.repository())
        model.filter.text = "umbrella"
        #expect(model.state.isLoading)
    }

    @Test func searchesAreKeptNewestFirstWithoutRepeats() async throws {
        let repository = LocalShopRepository(storage: .memory)
        let model = SearchViewModel(repository: repository)
        await model.load()
        #expect(model.isIdle)
        for words in ["mug", "vase", "umbrella", "stool", "lamp", " Mug ", "brass"] {
            model.filter.text = words
            model.remember()
        }
        #expect(model.recent == ["brass", "Mug", "lamp", "stool"], "Four at most, and nothing that found nothing")
        #expect(!model.isIdle)
        model.forget("lamp")
        #expect(model.recent == ["brass", "Mug", "stool"])
        await model.settled()
        #expect(try await repository.searches() == model.recent)
    }

    @Test func aRecentSearchRunsAgain() async {
        let model = SearchViewModel(repository: LocalShopRepository(storage: .memory))
        await model.load()
        model.repeatSearch("tamas vase")
        #expect(model.state.value?.map(\.id) == ["pebble"])
    }

    @Test func filtersCombine() async throws {
        let model = SearchViewModel(repository: LocalShopRepository(storage: .memory))
        await model.load()
        model.toggle(Category.table)
        model.toggle(ceiling: Money(major: 50))
        model.filter.sort = .priceUp
        let found = try #require(model.state.value)
        #expect(found.allSatisfy { $0.category == .table && $0.price <= Money(major: 50) })
        #expect(found.map(\.price) == found.map(\.price).sorted())
        #expect(model.filter.activeCount == 2)
        model.filter.clearFilters()
        #expect(!model.filter.isActive)
        #expect(model.filter.sort == .priceUp)
    }

    @Test func colourAndStockMustHoldForTheSameFinish() {
        var filter = ShopFilter(finishes: [.celadon], inStockOnly: true)
        let pot = TestShop.catalogue().products[0]
        // Only the green pot is celadon, and it is sold out. The blue one being in stock does not help.
        #expect(!filter.matches(pot))
        filter.inStockOnly = false
        #expect(filter.matches(pot))
        #expect(filter.pictured(pot)?.id == "green")
    }
}
