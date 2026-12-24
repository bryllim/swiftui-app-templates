import Foundation

/// A whole number of the smallest coin, so that sums never drift.
struct Money: Hashable, Codable, Sendable {
    var minorUnits: Int
    /// Three letters, as in ISO 4217.
    var currency: String

    /// The amount in whole units, exactly.
    var decimal: Decimal { Decimal(minorUnits) / pow(10, Currency.digits(currency)) }

    init(minorUnits: Int, currency: String) { (self.minorUnits, self.currency) = (minorUnits, currency) }

    /// The nearest whole number of coins, halves going up as they do at a till.
    init(_ amount: Decimal, currency: String) {
        var exact = amount * pow(10, Currency.digits(currency)), whole = Decimal()
        NSDecimalRound(&whole, &exact, 0, .plain)
        self.init(minorUnits: NSDecimalNumber(decimal: whole).intValue, currency: currency)
    }

    /// Reads what a person types: digits with one separator. More decimals than the currency has coins for are rounded.
    init?(typed text: String, currency: String, separator: String = Locale.autoupdatingCurrent.decimalSeparator ?? ".") {
        let plain = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: separator, with: ".")
        let parts = plain.split(separator: ".", omittingEmptySubsequences: false)
        guard !plain.isEmpty, plain.count <= 12, parts.count <= 2, parts.allSatisfy({ $0.allSatisfy(\.isASCIIDigit) }), parts.contains(where: { !$0.isEmpty }),
              let amount = Decimal(string: plain.hasPrefix(".") ? "0" + plain : plain, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        self.init(amount, currency: currency)
    }

    /// The same value in another currency. Rounded once, at the end.
    func converted(to other: String) -> Money? {
        guard other != currency else { return self }
        guard let from = Currency.find(currency), let to = Currency.find(other) else { return nil }
        return Money(decimal * to.perEuro / from.perEuro, currency: other)
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}

/// A currency, with a fixed rate that is only there to try the converter with. Replace `all` with rates of
/// your own before anyone relies on them.
struct Currency: Hashable, Sendable, Identifiable {
    var code: String
    var name: String
    /// How many of it one euro buys. A sample, not a quotation.
    var perEuro: Decimal
    /// How many decimals its smallest coin takes.
    var digits = 2
    var id: String { code }

    init(_ code: String, _ name: String, _ perEuro: String, digits: Int = 2) {
        (self.code, self.name, self.digits) = (code, name, digits)
        // From text, because a literal goes through a binary fraction on its way to a decimal one.
        self.perEuro = Decimal(string: perEuro, locale: Locale(identifier: "en_US_POSIX")) ?? 1
    }

    static let all: [Currency] = [
        Currency("GBP", "Pound sterling", "0.86"), Currency("EUR", "Euro", "1"), Currency("USD", "US dollar", "1.09"), Currency("JPY", "Japanese yen", "163", digits: 0),
        Currency("AUD", "Australian dollar", "1.65"), Currency("BRL", "Brazilian real", "5.9"), Currency("CAD", "Canadian dollar", "1.48"), Currency("CHF", "Swiss franc", "0.96"),
        Currency("CLP", "Chilean peso", "1020", digits: 0), Currency("CNY", "Chinese yuan", "7.8"), Currency("CZK", "Czech koruna", "25.2"), Currency("DKK", "Danish krone", "7.46"),
        Currency("HKD", "Hong Kong dollar", "8.5"), Currency("IDR", "Indonesian rupiah", "17500"), Currency("INR", "Indian rupee", "91"), Currency("ISK", "Icelandic króna", "149", digits: 0),
        Currency("KRW", "South Korean won", "1480", digits: 0), Currency("KWD", "Kuwaiti dinar", "0.335", digits: 3), Currency("MAD", "Moroccan dirham", "10.8"), Currency("MXN", "Mexican peso", "20"),
        Currency("NOK", "Norwegian krone", "11.7"), Currency("NZD", "New Zealand dollar", "1.8"), Currency("PHP", "Philippine peso", "62"), Currency("PLN", "Polish złoty", "4.3"),
        Currency("SEK", "Swedish krona", "11.4"), Currency("SGD", "Singapore dollar", "1.46"), Currency("THB", "Thai baht", "38.5"), Currency("TRY", "Turkish lira", "36"),
        Currency("VND", "Vietnamese dong", "27300", digits: 0), Currency("ZAR", "South African rand", "19.8")
    ]
    private static let byCode = Dictionary(all.map { ($0.code, $0) }, uniquingKeysWith: { first, _ in first })

    static func find(_ code: String) -> Currency? { byCode[code] }
    static func digits(_ code: String) -> Int { byCode[code]?.digits ?? 2 }

    /// What is paid with in a country the atlas has. Falls back on the euro, which most of the rest use.
    static func used(in country: String) -> String {
        switch country {
        case "United Kingdom": "GBP"
        case "United States": "USD"
        case "Japan": "JPY"
        case "Australia": "AUD"
        case "Brazil": "BRL"
        case "Canada": "CAD"
        case "Switzerland": "CHF"
        case "Chile": "CLP"
        case "China": "CNY"
        case "Czechia": "CZK"
        case "Denmark": "DKK"
        case "Hong Kong": "HKD"
        case "Indonesia": "IDR"
        case "India": "INR"
        case "Iceland": "ISK"
        case "South Korea": "KRW"
        case "Kuwait": "KWD"
        case "Morocco": "MAD"
        case "Mexico": "MXN"
        case "Norway": "NOK"
        case "New Zealand": "NZD"
        case "Philippines": "PHP"
        case "Poland": "PLN"
        case "Sweden": "SEK"
        case "Singapore": "SGD"
        case "Thailand": "THB"
        case "Türkiye", "Turkey": "TRY"
        case "Vietnam": "VND"
        case "South Africa": "ZAR"
        default: "EUR"
        }
    }
}

extension Trip {
    /// Everything spent, in one currency.
    func spent(in currency: String) -> Money { Self.sum(expenses, in: currency) }

    static func sum(_ expenses: [Expense], in currency: String) -> Money {
        // Like is added to like before anything is converted, so each currency is rounded once and not once an expense.
        let totals = Dictionary(grouping: expenses, by: \.amount.currency).map { Money(minorUnits: $1.reduce(0) { $0 + $1.amount.minorUnits }, currency: $0) }
        return Money(minorUnits: totals.reduce(0) { $0 + ($1.converted(to: currency)?.minorUnits ?? 0) }, currency: currency)
    }
}
