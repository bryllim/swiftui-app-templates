import Foundation

enum Category: String, Codable, Sendable, CaseIterable, Identifiable {
    case table, kitchen, light, room, cloth, upkeep

    var id: String { rawValue }

    var name: String {
        switch self {
        case .table: "Table"
        case .kitchen: "Kitchen"
        case .light: "Light"
        case .room: "Room"
        case .cloth: "Cloth"
        case .upkeep: "Upkeep"
        }
    }
}

/// A small workshop. All of them are invented.
struct Maker: Identifiable, Codable, Sendable, Hashable {
    let id: String
    var name: String
    var place: String
    var craft: String
}

struct Variant: Identifiable, Codable, Sendable, Hashable {
    /// Unique within its product, such as "chalk".
    let id: String
    var name: String
    var colours: Colourway
    /// How many of the current batch are left to buy.
    var stock: Int

    var isSoldOut: Bool { stock <= 0 }
}

struct Dimensions: Codable, Sendable, Hashable {
    /// Millimetres, so nothing needs rounding.
    var width: Int
    var height: Int
    var depth: Int
    /// Grams.
    var weight: Int

    static func centimetres(_ millimetres: Int) -> String {
        (Double(millimetres) / 10).formatted(.number.precision(.fractionLength(0...1))) + " cm"
    }

    var weightText: String {
        weight >= 1000
            ? (Double(weight) / 1000).formatted(.number.precision(.fractionLength(0...1))) + " kg"
            : "\(weight) g"
    }
}

struct Product: Identifiable, Codable, Sendable, Hashable {
    let id: String
    var name: String
    /// What it is, in a few plain words.
    var kind: String
    var form: ObjectForm
    var category: Category
    var maker: Maker
    var price: Money
    /// The maker's own words.
    var note: String
    var material: String
    var care: String
    var size: Dimensions
    /// How many were made this time, across every variant.
    var batch: Int
    var variants: [Variant]

    var stock: Int { variants.reduce(0) { $0 + max($1.stock, 0) } }
    var isSoldOut: Bool { stock == 0 }

    func variant(_ id: String?) -> Variant? { variants.first { $0.id == id } }

    /// The one to show first: something that can actually be bought.
    var leading: Variant? { variants.first { !$0.isSoldOut } ?? variants.first }
}

/// Points at one exact thing that can be bought.
struct ItemKey: Codable, Sendable, Hashable, Identifiable {
    var productID: String
    var variantID: String

    var id: String { "\(productID)/\(variantID)" }
}
