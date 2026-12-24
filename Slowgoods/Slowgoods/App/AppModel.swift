import Foundation
import Observation

/// Composition root and router: builds the services once, owns the view models that several screens
/// share, and records what is open. Screens never reach for this; they are handed what they need.
@MainActor
@Observable
final class AppModel {
    struct ProductRoute: Identifiable, Equatable {
        let id = UUID()
        let key: ItemKey
        let source: CGRect
    }

    struct OrderRoute: Identifiable, Equatable {
        let id = UUID()
        /// Nil opens the newest.
        let orderID: UUID?
    }

    let repository: any ShopRepository
    let payment: any PaymentProvider

    let shop: ShopViewModel
    let bag: BagViewModel
    let saved: SavedViewModel
    let orders: OrdersViewModel

    let search: SearchViewModel

    var tab: ShopTab = .shop
    private(set) var product: (route: ProductRoute, model: ProductViewModel)?
    private(set) var order: (route: OrderRoute, model: OrderViewModel)?
    private(set) var checkout: CheckoutViewModel?

    /// Things in the air on their way to the bag. They are counted once they land.
    private(set) var flights: [Flight] = []
    var bagCount: Int? { bag.count.map { max($0 - flights.count, 0) } }

    init(repository: any ShopRepository, payment: any PaymentProvider = DemoPaymentProvider()) {
        self.repository = repository
        self.payment = payment
        shop = ShopViewModel(repository: repository)
        bag = BagViewModel(repository: repository)
        saved = SavedViewModel(repository: repository)
        search = SearchViewModel(repository: repository)
        orders = OrdersViewModel(repository: repository)
    }

    /// The bag's count and what is saved are visible from anywhere, so they load first.
    func start() async {
        async let bag: Void = bag.load()
        async let saved: Void = saved.load()
        _ = await (bag, saved)
    }

    // MARK: Opening and closing

    func open(_ key: ItemKey, from source: CGRect) {
        guard product == nil else { return }
        product = (ProductRoute(key: key, source: source), ProductViewModel(key: key, expected: shop.state.value?.product(key.productID), repository: repository, bag: bag, saved: saved))
    }

    func closeProduct() { product = nil }

    func follow(_ orderID: UUID?) {
        order = (OrderRoute(orderID: orderID), OrderViewModel(orderID: orderID, repository: repository))
    }

    func closeOrder() { order = nil }

    /// Waits for the last change to the bag to be saved, because checkout reads the saved one.
    func openCheckout() async {
        guard checkout == nil else { return }
        await bag.settled()
        checkout = CheckoutViewModel(repository: repository, payment: payment) { [weak self] _ in
            guard let self else { return }
            await bag.load()
            await shop.load()
            await orders.load()
            // Its stock may have gone down.
            await saved.load()
        }
    }

    func closeCheckout() {
        guard let closing = checkout else { return }
        checkout = nil
        // Delivery may have been changed there.
        Task {
            await closing.settled()
            await bag.load()
        }
    }

    // MARK: Flights

    func launch(_ flight: Flight) { flights.append(flight) }
    func land(_ flight: Flight) { flights.removeAll { $0.id == flight.id } }
}
