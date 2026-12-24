import Foundation

extension Catalogue {
    /// Everything the shop sells this season.
    static let seed = Catalogue(products: table + kitchen + light + room + cloth + upkeep, lookbook: [
        ItemKey(productID: "boil", variantID: "walnut"),
        ItemKey(productID: "pebble", variantID: "chalk"),
        ItemKey(productID: "toadstool", variantID: "brass"),
        ItemKey(productID: "patience", variantID: "iron"),
        ItemKey(productID: "hour", variantID: "walnut"),
        ItemKey(productID: "halm", variantID: "tenmoku")
    ])

    static func finish(_ id: String, _ name: String, _ main: Finish, _ accent: Finish, stock: Int) -> Variant {
        Variant(id: id, name: name, colours: Colourway(main: main, accent: accent), stock: stock)
    }
}
