import Foundation

/// Only what the customer chose. Names, prices and stock are looked up fresh every time,
/// so an old bag can never carry an old price to the till.
struct Bag: Codable, Sendable, Hashable {
    struct Line: Codable, Sendable, Hashable, Identifiable {
        var key: ItemKey
        var quantity: Int

        var id: String { key.id }
    }

    var lines: [Line] = []
    var delivery: DeliveryMethod = .standard
    var code: String?

    static let empty = Bag()

    /// No more than this of any one thing, however many are in stock. Batches are small.
    static let mostPerLine = 4

    static func limit(stock: Int) -> Int { min(max(stock, 0), mostPerLine) }

    var count: Int { lines.reduce(0) { $0 + $1.quantity } }

    func quantity(of key: ItemKey) -> Int { lines.first { $0.key == key }?.quantity ?? 0 }

    enum AddResult: Sendable, Equatable {
        case added, soldOut
        /// Already holding as many as allowed.
        case atLimit(Int)
    }

    mutating func add(_ key: ItemKey, stock: Int) -> AddResult {
        let limit = Self.limit(stock: stock)
        guard limit > 0 else { return .soldOut }
        guard let index = lines.firstIndex(where: { $0.key == key }) else {
            lines.append(Line(key: key, quantity: 1))
            return .added
        }
        guard lines[index].quantity < limit else { return .atLimit(limit) }
        lines[index].quantity += 1
        return .added
    }

    mutating func setQuantity(_ quantity: Int, of key: ItemKey, stock: Int) {
        guard let index = lines.firstIndex(where: { $0.key == key }) else { return }
        let allowed = min(quantity, Self.limit(stock: stock))
        if allowed <= 0 {
            lines.remove(at: index)
        } else {
            lines[index].quantity = allowed
        }
    }

    /// Something the shop had to change because stock moved while the bag was put aside.
    struct Adjustment: Sendable, Hashable, Identifiable {
        var key: ItemKey
        var from: Int
        var to: Int

        var id: String { key.id }
    }

    /// Brings quantities back within stock and reports each change, so nothing shrinks silently.
    mutating func reconcile(stock: (ItemKey) -> Int) -> [Adjustment] {
        var changes: [Adjustment] = []
        for line in lines {
            let allowed = min(line.quantity, Self.limit(stock: stock(line.key)))
            guard allowed != line.quantity else { continue }
            changes.append(Adjustment(key: line.key, from: line.quantity, to: allowed))
            setQuantity(allowed, of: line.key, stock: stock(line.key))
        }
        return changes
    }
}
