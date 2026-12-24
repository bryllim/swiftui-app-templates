import Foundation

/// A bag made readable: each line joined to its product, and the sums worked out.
struct BagContents: Sendable, Hashable {
    struct Line: Sendable, Hashable, Identifiable {
        var product: Product
        var variant: Variant
        var quantity: Int

        var key: ItemKey { ItemKey(productID: product.id, variantID: variant.id) }
        var id: String { key.id }
        var sum: Money { product.price * quantity }
        var limit: Int { Bag.limit(stock: variant.stock) }
    }

    var lines: [Line]
    var delivery: DeliveryMethod
    var code: Pricing.CodeResult
    var totals: Pricing.Totals

    init(_ bag: Bag, catalogue: Catalogue, pricing: Pricing) {
        lines = bag.lines.compactMap { line in
            guard let product = catalogue.product(line.key.productID), let variant = product.variant(line.key.variantID) else { return nil }
            return Line(product: product, variant: variant, quantity: line.quantity)
        }
        delivery = bag.delivery
        let priced = lines.map { (price: $0.product.price, quantity: $0.quantity) }
        totals = pricing.totals(lines: priced, delivery: bag.delivery, code: bag.code)
        code = pricing.check(bag.code, goods: totals.goods)
    }
}
