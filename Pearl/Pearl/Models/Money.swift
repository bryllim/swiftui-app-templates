import Foundation

/// An amount in the ledger's currency, held as whole minor units (cents, sen, fils).
///
/// Integers only: adding 0.1 and 0.2 a few hundred times is exactly how a budget app
/// ends up a cent out and loses someone's trust.
struct Money: Hashable, Comparable, Sendable {
    var minor: Int

    init(_ minor: Int) { self.minor = minor }

    static let zero = Money(0)

    var isNegative: Bool { minor < 0 }
    var magnitude: Money { Money(abs(minor)) }

    static func < (lhs: Money, rhs: Money) -> Bool { lhs.minor < rhs.minor }
    static func + (lhs: Money, rhs: Money) -> Money { Money(lhs.minor + rhs.minor) }
    static func - (lhs: Money, rhs: Money) -> Money { Money(lhs.minor - rhs.minor) }
    static prefix func - (value: Money) -> Money { Money(-value.minor) }
    static func += (lhs: inout Money, rhs: Money) { lhs = lhs + rhs }

    /// Splits an amount over `count` days, rounding down so the shares never add up to more
    /// than there is. The odd cents stay in the pool and surface on the last day.
    func share(over count: Int) -> Money {
        guard count > 0 else { return self }
        let quotient = minor / count
        let needsFloor = minor % count != 0 && minor < 0
        return Money(needsFloor ? quotient - 1 : quotient)
    }

    /// How much of `whole` this is. Zero when there is nothing to compare against.
    func fraction(of whole: Money) -> Double {
        whole.minor > 0 ? Double(minor) / Double(whole.minor) : 0
    }
}

extension Money: Codable {
    init(from decoder: any Decoder) throws {
        minor = try decoder.singleValueContainer().decode(Int.self)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(minor)
    }
}

extension Sequence {
    func total(_ amount: (Element) -> Money) -> Money {
        reduce(.zero) { $0 + amount($1) }
    }
}
