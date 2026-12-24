import Foundation
import Observation

/// Turns one currency into another at the sample rates.
@MainActor
@Observable
final class ConverterModel: ScreenModel {
    enum Side: Hashable, Sendable { case from, to }

    var state = LoadState<Bool>.loading
    let desk: Desk
    var amount = "50"
    private(set) var from = "EUR"
    private(set) var to = "GBP"
    var choosing: Side?

    init(desk: Desk) { self.desk = desk }

    func content(from logbook: Logbook) -> Bool? {
        to = logbook.settings.currency
        let trip = desk.trip(in: logbook)
        from = Currency.used(in: Atlas.place(trip?.destination)?.country ?? "")
        // At home there is nothing to convert, so it starts with something that is not home's.
        if from == to { from = to == "EUR" ? "USD" : "EUR" }
        amount = "\(Self.round(from).first ?? 50)"
        return true
    }

    var result: String {
        guard let money = Money(typed: amount, currency: from)?.converted(to: to) else { return "–" }
        return Wording.money(money)
    }

    /// `1 EUR is 0.8600 GBP`
    var rate: String {
        guard let a = Currency.find(from), let b = Currency.find(to) else { return "" }
        let one = b.perEuro / a.perEuro
        return "1 \(from) is \(one.formatted(.number.precision(.significantDigits(1...4)))) \(to)"
    }

    /// Round amounts worked out in advance, for reading a price tag at a glance.
    var table: [(from: String, to: String)] {
        Self.round(from).map { whole in
            let money = Money(Decimal(whole), currency: from)
            return (Wording.money(money), money.converted(to: to).map { Wording.money($0) } ?? "–")
        }
    }

    /// Notes and coins of about the same worth whatever the currency: 5, 10, 20, 50 and 100 euros of it.
    private static func round(_ code: String) -> [Int] {
        let perEuro = NSDecimalNumber(decimal: Currency.find(code)?.perEuro ?? 1).doubleValue
        let step = pow(10, (log10(perEuro)).rounded())
        return [5, 10, 20, 50, 100].map { max(Int(Double($0) * step), 1) }
    }

    func swap() { (from, to) = (to, from) }

    func choose(_ code: String) {
        switch choosing {
        // Choosing the one on the other side trades places, since nobody converts pounds into pounds.
        case .from: if code == to { swap() } else { from = code }
        case .to: if code == from { swap() } else { to = code }
        case nil: break
        }
        choosing = nil
    }
}
