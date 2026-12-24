import Foundation
import Observation

@MainActor
@Observable
final class ProductViewModel {
    enum AddOutcome: Sendable, Equatable {
        case added
        case refused(String)
    }

    private(set) var state: LoadState<Product> = .loading
    private(set) var selection: Variant?
    let productID: String
    /// What the shop already had, to give a loading page its shape.
    let expected: Product?

    /// The finish it was opened in, if it says.
    let wantedVariant: String?
    private let repository: any ShopRepository
    private let bag: BagViewModel
    private let saved: SavedViewModel

    init(key: ItemKey, expected: Product? = nil, repository: any ShopRepository, bag: BagViewModel, saved: SavedViewModel) {
        self.expected = expected
        productID = key.productID
        wantedVariant = key.variantID
        self.repository = repository
        self.bag = bag
        self.saved = saved
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            guard let product = try await repository.catalogue().product(productID) else {
                state = .empty
                return
            }
            selection = product.variant(selection?.id ?? wantedVariant) ?? product.leading
            state = .loaded(product)
        } catch {
            state = .failed(ShopFault(error))
        }
    }

    func choose(_ variant: Variant) { selection = variant }

    private var key: ItemKey? { selection.map { ItemKey(productID: productID, variantID: $0.id) } }

    var inBag: Int { key.map(bag.quantity) ?? 0 }
    var isSaved: Bool { saved.isSaved(productID) }

    func toggleSaved() async {
        guard let key else { return }
        await saved.toggle(key)
    }

    /// What the button at the bottom of the page can do right now.
    enum Offer: Equatable {
        case add
        case soldOut
        case limitReached(Int)
    }

    var offer: Offer {
        guard let selection, !selection.isSoldOut else { return .soldOut }
        let limit = Bag.limit(stock: selection.stock)
        return inBag >= limit ? .limitReached(limit) : .add
    }

    func add() async -> AddOutcome {
        guard let key else { return .refused("Choose a finish first.") }
        return outcome(await bag.add(key))
    }

    /// The same without waiting. Nil in the rare moment before the bag has loaded, when `add` is the one to use.
    func addNow() -> AddOutcome? {
        guard let key, let result = bag.addNow(key) else { return nil }
        return outcome(result)
    }

    private func outcome(_ result: Bag.AddResult?) -> AddOutcome {
        switch result {
        case .added: .added
        case nil: .refused("We could not reach your bag. Try again in a moment.")
        case .soldOut: .refused("The last one has just gone.")
        case .atLimit(let limit): .refused(limit == 1 ? "That is the only one left, and it is in your bag." : "All \(limit) you can have are in your bag.")
        }
    }
}
