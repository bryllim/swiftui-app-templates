import Foundation

struct Catalogue: Codable, Sendable, Hashable {
    var products: [Product]
    /// The few that open the shop, one to a page, chosen by hand.
    var lookbook: [ItemKey]

    static let empty = Catalogue(products: [], lookbook: [])

    func product(_ id: String) -> Product? { products.first { $0.id == id } }
    func stock(of key: ItemKey) -> Int { product(key.productID)?.variant(key.variantID)?.stock ?? 0 }
}

struct SavedItem: Codable, Sendable, Hashable, Identifiable {
    var key: ItemKey
    var savedAt: Date

    /// One mark per product; the variant is just the one that was showing.
    var id: String { key.productID }
}
