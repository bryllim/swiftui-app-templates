import Foundation
import Testing
@testable import Slowgoods

/// Every screen's view model, seen only as something that loads.
@MainActor
struct Loader {
    let name: String
    let load: () async -> Void
    let phase: () -> Phase

    enum Phase: Equatable { case loading, empty, loaded, failed(ShopFault) }

    nonisolated static let names = ["shop", "product", "search", "bag", "checkout", "orders", "order", "saved"]

    static func make(_ name: String, _ repository: any ShopRepository) -> Loader {
        func loader<Value>(_ load: @escaping () async -> Void, _ state: @escaping () -> LoadState<Value>) -> Loader {
            Loader(name: name, load: load) {
                switch state() {
                case .loading: .loading
                case .empty: .empty
                case .loaded: .loaded
                case .failed(let fault): .failed(fault)
                }
            }
        }
        switch name {
        case "shop":
            let model = ShopViewModel(repository: repository)
            return loader(model.load) { model.state }
        case "product":
            let model = ProductViewModel(key: ItemKey(productID: "patience", variantID: "iron"), repository: repository,
                                         bag: BagViewModel(repository: repository), saved: SavedViewModel(repository: repository))
            return loader(model.load) { model.state }
        case "search":
            let model = SearchViewModel(repository: repository)
            return loader(model.load) { model.state }
        case "bag":
            let model = BagViewModel(repository: repository)
            return loader(model.load) { model.state }
        case "checkout":
            let model = CheckoutViewModel(repository: repository, payment: DemoPaymentProvider(pause: .zero))
            return loader(model.load) { model.state }
        case "orders":
            let model = OrdersViewModel(repository: repository)
            return loader(model.load) { model.state }
        case "order":
            let model = OrderViewModel(orderID: nil, repository: repository)
            return loader(model.load) { model.state }
        default:
            let model = SavedViewModel(repository: repository)
            return loader(model.load) { model.state }
        }
    }
}

@MainActor
struct LoadStateTests {
    private func scenario(_ scenario: ScenarioRepository.Scenario) -> ScenarioRepository {
        ScenarioRepository(LocalShopRepository(storage: .memory, firstLaunch: .seeded()), scenario: scenario)
    }

    @Test(arguments: Loader.names) func loadingThenLoaded(name: String) async {
        let loader = Loader.make(name, scenario(.normal))
        #expect(loader.phase() == .loading)
        await loader.load()
        #expect(loader.phase() == .loaded)
    }

    @Test(arguments: Loader.names) func loadingThenEmpty(name: String) async {
        let loader = Loader.make(name, scenario(.empty))
        await loader.load()
        #expect(loader.phase() == .empty)
    }

    @Test(arguments: Loader.names) func staysLoadingWhileTheShopIsSilent(name: String) async {
        let loader = Loader.make(name, scenario(.stalled))
        let task = Task { await loader.load() }
        try? await Task.sleep(for: .milliseconds(30))
        #expect(loader.phase() == .loading)
        task.cancel()
        await task.value
    }

    @Test(arguments: Loader.names) func failsThenRetryWorks(name: String) async {
        let repository = scenario(.failing(.offline))
        let loader = Loader.make(name, repository)
        await loader.load()
        #expect(loader.phase() == .failed(.offline))
        await loader.load()
        #expect(loader.phase() == .failed(.offline))
        await repository.become(.normal)
        await loader.load()
        #expect(loader.phase() == .loaded)
    }

    @Test(arguments: Loader.names) func retryShowsLoadingAgain(name: String) async {
        let repository = scenario(.failing(.storage))
        let loader = Loader.make(name, repository)
        await loader.load()
        await repository.become(.stalled)
        let task = Task { await loader.load() }
        #expect(await eventually { loader.phase() == .loading })
        task.cancel()
        await task.value
    }
}
