import Foundation

/// The rules of the till, in one place.
struct Pricing: Sendable, Hashable {
    /// Prices are shown with tax inside them, as they are in most of Europe. Use `.added` for
    /// places that put tax on at the end.
    enum Tax: Sendable, Hashable {
        case included(basisPoints: Int)
        case added(basisPoints: Int)
    }

    var tax: Tax = .included(basisPoints: 2100)
    var freeDeliveryFrom = Money(major: 90)
    var codes: [DiscountCode] = [.slowly, .firstPot]

    static let standard = Pricing()

    struct Totals: Codable, Sendable, Hashable {
        var goods: Money = .zero
        var discount: Money = .zero
        var delivery: Money = .zero
        var tax: Money = .zero
        /// False when tax was put on top of the goods and delivery.
        var taxIsIncluded = true
        var total: Money = .zero
        /// How much more would make standard delivery free. Nil when it already is, or cannot be.
        var untilFreeDelivery: Money?
    }

    enum CodeResult: Sendable, Hashable {
        case none
        case applied(DiscountCode, Money)
        case unknown(String)
        /// The code is real, but the bag is short by this much.
        case needs(DiscountCode, Money)
    }

    func check(_ entry: String?, goods: Money) -> CodeResult {
        let typed = (entry ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !typed.isEmpty else { return .none }
        guard let code = codes.first(where: { $0.id == typed }) else { return .unknown(typed) }
        guard goods >= code.minimum else { return .needs(code, code.minimum - goods) }
        return .applied(code, min(code.amount(off: goods), goods))
    }

    /// The free-delivery line is measured before any discount: using a code should never
    /// cost someone the delivery they had already earned.
    func totals(lines: [(price: Money, quantity: Int)], delivery method: DeliveryMethod, code: String?) -> Totals {
        guard !lines.isEmpty else { return Totals() }
        let goods = lines.reduce(Money.zero) { $0 + $1.price * $1.quantity }
        var discount = Money.zero
        if case .applied(_, let amount) = check(code, goods: goods) { discount = amount }

        let earnsFree = method.canBeFree && goods >= freeDeliveryFrom
        let delivery = earnsFree ? .zero : method.price
        let short = method.canBeFree && !earnsFree ? freeDeliveryFrom - goods : nil

        let sum = goods - discount + delivery
        switch tax {
        case .included(let rate):
            return Totals(goods: goods, discount: discount, delivery: delivery, tax: sum.taxIncluded(basisPoints: rate),
                          taxIsIncluded: true, total: sum, untilFreeDelivery: short)
        case .added(let rate):
            let tax = sum.share(basisPoints: rate)
            return Totals(goods: goods, discount: discount, delivery: delivery, tax: tax,
                          taxIsIncluded: false, total: sum + tax, untilFreeDelivery: short)
        }
    }
}

struct DiscountCode: Identifiable, Sendable, Hashable {
    enum Kind: Sendable, Hashable {
        case percent(basisPoints: Int)
        case amount(Money)
    }

    /// What the customer types, in capitals.
    let id: String
    var kind: Kind
    var minimum: Money = .zero

    func amount(off goods: Money) -> Money {
        switch kind {
        case .percent(let points): goods.share(basisPoints: points)
        case .amount(let money): money
        }
    }

    static let slowly = DiscountCode(id: "SLOWLY", kind: .percent(basisPoints: 1000))
    static let firstPot = DiscountCode(id: "FIRSTPOT", kind: .amount(Money(major: 5)), minimum: Money(major: 40))
}
