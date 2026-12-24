import Foundation

/// Search text and filters, and the rule for what matches them.
struct ShopFilter: Sendable, Hashable {
    enum Sort: String, CaseIterable, Sendable, Identifiable {
        case shopOrder, priceUp, priceDown, scarcest

        var id: String { rawValue }
        var name: String {
            switch self {
            case .shopOrder: "Shop order"
            case .priceUp: "Price, low first"
            case .priceDown: "Price, high first"
            case .scarcest: "Fewest left"
            }
        }
    }

    var text = ""
    var categories: Set<Category> = []
    var finishes: Set<Finish> = []
    /// Nil for any price.
    var ceiling: Money?
    var inStockOnly = false
    var sort: Sort = .shopOrder

    /// The price steps offered.
    static let ceilings = [Money(major: 50), Money(major: 100), Money(major: 200)]
    /// The finishes worth filtering by.
    static let finishes: [Finish] = [.chalk, .ash, .iron, .celadon, .midnight, .oak, .walnut, .ebony, .steel, .brass]

    var isActive: Bool { !categories.isEmpty || !finishes.isEmpty || ceiling != nil || inStockOnly }
    var activeCount: Int { categories.count + finishes.count + (ceiling == nil ? 0 : 1) + (inStockOnly ? 1 : 0) }

    mutating func clearFilters() {
        let kept = (text, sort)
        self = ShopFilter()
        (text, sort) = kept
    }

    func matches(_ product: Product) -> Bool {
        guard categories.isEmpty || categories.contains(product.category) else { return false }
        if let ceiling, product.price > ceiling { return false }
        guard variants(of: product).contains(where: { !inStockOnly || !$0.isSoldOut }) else { return false }

        // Every word must be found somewhere, ignoring case and accents, so "tamas mug" works.
        let haystack = ([product.name, product.kind, product.maker.name, product.maker.craft, product.material, product.category.name]
            + product.variants.map(\.name)).joined(separator: " ").folded
        return text.folded.split(separator: " ").allSatisfy { haystack.contains($0) }
    }

    /// The variants in one of the chosen finishes, or all of them.
    func variants(of product: Product) -> [Variant] {
        guard !finishes.isEmpty else { return product.variants }
        return product.variants.filter { finishes.contains($0.colours.main) || finishes.contains($0.colours.accent) }
    }

    /// The variant to picture in the results: one that answers the filter, in stock if possible.
    func pictured(_ product: Product) -> Variant? {
        let fitting = variants(of: product)
        return fitting.first { !$0.isSoldOut } ?? fitting.first ?? product.leading
    }

    func apply(to products: [Product]) -> [Product] {
        let found = products.filter(matches)
        switch sort {
        case .shopOrder: return found
        case .priceUp: return found.sorted { $0.price < $1.price }
        case .priceDown: return found.sorted { $0.price > $1.price }
        case .scarcest: return found.sorted { ($0.isSoldOut ? .max : $0.stock) < ($1.isSoldOut ? .max : $1.stock) }
        }
    }
}

private extension String {
    var folded: String { folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased() }
}
