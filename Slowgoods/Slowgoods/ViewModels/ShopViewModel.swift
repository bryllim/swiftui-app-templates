import Foundation
import Observation

@MainActor
@Observable
final class ShopViewModel {
    private(set) var state: LoadState<Catalogue> = .loading
    /// Nil shows everything.
    private(set) var category: Category?
    private let repository: any ShopRepository

    init(repository: any ShopRepository, category: Category? = nil) {
        self.repository = repository
        self.category = category
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let catalogue = try await repository.catalogue()
            state = catalogue.products.isEmpty ? .empty : .loaded(catalogue)
        } catch {
            state = .failed(ShopFault(error))
        }
    }

    func show(_ category: Category?) { self.category = category }

    typealias Look = (product: Product, variant: Variant)

    /// The opening pages: each product with the finish it is shown in.
    var lookbook: [Look] { state.value.map(Self.looks) ?? [] }

    static func looks(in catalogue: Catalogue) -> [Look] {
        catalogue.lookbook.compactMap { key in
            guard let product = catalogue.product(key.productID), let variant = product.variant(key.variantID) else { return nil }
            return (product, variant)
        }
    }

    func count(in category: Category?) -> Int { products(in: category).count }

    /// The index under the lookbook.
    var index: [Product] { products(in: category) }

    private func products(in category: Category?) -> [Product] {
        state.value?.products.filter { category == nil || $0.category == category } ?? []
    }
}
