import Foundation

/// An amount in minor units (cents). Prices are never held in floating point.
struct Money: Codable, Sendable, Hashable, Comparable {
    var minor: Int

    static let zero = Money(minor: 0)

    init(minor: Int) { self.minor = minor }

    init(major: Int, _ cents: Int = 0) { minor = major * 100 + cents }

    static func + (a: Money, b: Money) -> Money { Money(minor: a.minor + b.minor) }
    static func - (a: Money, b: Money) -> Money { Money(minor: a.minor - b.minor) }
    static func * (a: Money, quantity: Int) -> Money { Money(minor: a.minor * quantity) }
    static func < (a: Money, b: Money) -> Bool { a.minor < b.minor }

    /// A share in basis points (1000 = 10%), rounded half up in whole cents.
    func share(basisPoints: Int) -> Money { fraction(basisPoints, of: 10_000) }

    /// The tax already inside a price: at 21%, 21/121 of it.
    func taxIncluded(basisPoints: Int) -> Money { fraction(basisPoints, of: 10_000 + basisPoints) }

    private func fraction(_ part: Int, of whole: Int) -> Money {
        let product = minor * part
        let rounded = (abs(product) * 2 + whole) / (whole * 2)
        return Money(minor: product < 0 ? -rounded : rounded)
    }

    // MARK: Display

    /// The shop trades in one currency. Change it here.
    static let currencyCode = "EUR"

    private var decimal: Decimal { Decimal(minor) / 100 }

    /// Two decimals always, for sums that sit in a column.
    var exact: String {
        decimal.formatted(.currency(code: Self.currencyCode).precision(.fractionLength(2)))
    }

    /// Drops ".00", for price tags.
    var tag: String {
        minor % 100 == 0 ? decimal.formatted(.currency(code: Self.currencyCode).precision(.fractionLength(0))) : exact
    }
}
