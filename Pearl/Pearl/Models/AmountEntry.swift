import Foundation

/// What the number pad has typed so far.
///
/// Digits are kept as text and only become `Money` when read, so "4." and "4.50" stay as typed
/// and no floating point is involved. A plus key adds amounts up, for splitting a receipt.
struct AmountEntry: Hashable, Sendable {
    enum Key: Hashable, Sendable {
        case digit(Int)
        case decimal
        case plus
        case delete
        case clear
    }

    let currency: Currency
    private(set) var settled: [Money]
    private(set) var typed: String

    /// Whole-unit digits allowed. Past this it is a slip, not a purchase.
    private static let maximumWholeDigits = 8

    init(currency: Currency, amount: Money = .zero) {
        self.currency = currency
        settled = []
        typed = Self.text(for: amount, currency: currency)
    }

    var total: Money { settled.total(\.self) + typedMoney }
    var isZero: Bool { total.minor == 0 }
    var isAdding: Bool { !settled.isEmpty }
    var typedMoney: Money { Self.money(from: typed, currency: currency) }

    /// Returns false when the key did nothing, so the pad can say so with a small shake.
    @discardableResult
    mutating func press(_ key: Key) -> Bool {
        switch key {
        case .digit(let digit): return append(digit)
        case .decimal:
            guard currency.fractionDigits > 0, !typed.contains(".") else { return false }
            typed += typed.isEmpty ? "0." : "."
            return true
        case .plus:
            guard typedMoney.minor > 0 else { return false }
            settled.append(typedMoney)
            typed = ""
            return true
        case .delete:
            if !typed.isEmpty {
                typed.removeLast()
            } else if let last = settled.popLast() {
                typed = Self.text(for: last, currency: currency)
            } else {
                return false
            }
            return true
        case .clear:
            guard !typed.isEmpty || !settled.isEmpty else { return false }
            typed = ""
            settled = []
            return true
        }
    }

    @discardableResult
    private mutating func append(_ digit: Int) -> Bool {
        if let point = typed.firstIndex(of: ".") {
            let decimals = typed.distance(from: point, to: typed.endIndex) - 1
            guard decimals < currency.fractionDigits else { return false }
        } else {
            guard typed.count < Self.maximumWholeDigits else { return false }
            if typed == "0" { typed = "" }
            if typed.isEmpty && digit == 0 && currency.fractionDigits == 0 { return false }
        }
        typed += String(digit)
        return true
    }

    private static func money(from text: String, currency: Currency) -> Money {
        let halves = text.split(separator: ".", omittingEmptySubsequences: false)
        let whole = halves.first.flatMap { Int($0) } ?? 0
        guard halves.count > 1 else { return Money(whole * currency.minorPerMajor) }
        let decimals = halves[1].padding(toLength: currency.fractionDigits, withPad: "0", startingAt: 0)
        return Money(whole * currency.minorPerMajor + (Int(decimals) ?? 0))
    }

    private static func text(for amount: Money, currency: Currency) -> String {
        guard amount.minor > 0 else { return "" }
        let whole = amount.minor / currency.minorPerMajor
        let rest = amount.minor % currency.minorPerMajor
        guard rest > 0 else { return String(whole) }
        let digits = String(rest)
        let padding = String(repeating: "0", count: currency.fractionDigits - digits.count)
        return "\(whole).\(padding)\(digits)"
    }
}
