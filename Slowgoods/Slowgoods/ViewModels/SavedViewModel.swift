import Foundation
import Observation

/// Saved items. Lives as long as the app, so marks agree wherever they appear.
@MainActor
@Observable
final class SavedViewModel {
    struct Row: Sendable, Hashable, Identifiable {
        var product: Product
        var variant: Variant
        var savedAt: Date
        var id: String { product.id }
        var key: ItemKey { ItemKey(productID: product.id, variantID: variant.id) }

        init(product: Product, variant: Variant, savedAt: Date) { (self.product, self.variant, self.savedAt) = (product, variant, savedAt) }

        /// Nil when the product is no longer made.
        init?(_ item: SavedItem, in catalogue: Catalogue) {
            guard let product = catalogue.product(item.key.productID), let variant = product.variant(item.key.variantID) ?? product.leading else { return nil }
            self.init(product: product, variant: variant, savedAt: item.savedAt)
        }
    }

    private(set) var state: LoadState<[Row]> = .loading
    private(set) var saveFault: ShopFault?
    private let repository: any ShopRepository
    private let now: @Sendable () -> Date
    private var catalogue = Catalogue.empty

    init(repository: any ShopRepository, now: @escaping @Sendable () -> Date = { Date() }) {
        self.repository = repository
        self.now = now
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let (catalogue, items) = try await (repository.catalogue(), repository.savedItems())
            self.catalogue = catalogue
            show(items.compactMap { Row($0, in: catalogue) })
        } catch {
            state = .failed(ShopFault(error))
        }
    }

    private func show(_ rows: [Row]) { state = rows.isEmpty ? .empty : .loaded(rows) }

    func isSaved(_ productID: String) -> Bool { state.value?.contains { $0.id == productID } ?? false }

    func toggle(_ key: ItemKey) async {
        if catalogue.products.isEmpty { await load() }
        let rows = state.value ?? []
        let wasSaved = rows.contains { $0.id == key.productID }
        var changed = rows.filter { $0.id != key.productID }
        if !wasSaved, let row = Row(SavedItem(key: key, savedAt: now()), in: catalogue) { changed.insert(row, at: 0) }
        show(changed)
        do {
            try await repository.setSaved(!wasSaved, key)
            saveFault = nil
        } catch {
            saveFault = ShopFault(error)
            show(rows)
        }
    }

    func dismissSaveFault() { saveFault = nil }
}
