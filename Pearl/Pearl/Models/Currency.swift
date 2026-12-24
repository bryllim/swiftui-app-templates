import Foundation

/// An ISO 4217 currency. Only the code is stored; the number of decimal places follows from it.
struct Currency: Hashable, Identifiable, Sendable {
    let code: String

    init(_ code: String) { self.code = code }

    var id: String { code }

    var fractionDigits: Int {
        if Self.withoutMinorUnit.contains(code) { return 0 }
        if Self.withThousandths.contains(code) { return 3 }
        return 2
    }

    /// Minor units in one major unit: 100 for dollars, 1 for yen, 1000 for dinars.
    var minorPerMajor: Int {
        (0..<fractionDigits).reduce(1) { value, _ in value * 10 }
    }

    /// The currencies offered in the month plan. Any ISO code works; add yours here.
    static let offered = ["USD", "EUR", "GBP", "PHP", "JPY", "AUD", "CAD", "INR", "KWD"].map(Currency.init)

    static let usd = Currency("USD")

    private static let withoutMinorUnit: Set<String> = ["JPY", "KRW", "VND", "CLP", "ISK", "UGX", "XAF", "XOF"]
    private static let withThousandths: Set<String> = ["KWD", "BHD", "OMR", "JOD", "TND", "IQD", "LYD"]
}

extension Currency: Codable {
    init(from decoder: any Decoder) throws {
        code = try decoder.singleValueContainer().decode(String.self)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(code)
    }
}

/// Turns `Money` into text for one currency and locale.
struct MoneyFormat: Hashable, Sendable {
    var currency: Currency
    var locale: Locale = .autoupdatingCurrent

    enum Precision: Sendable {
        /// Every decimal the currency has: $4.50, ¥450, KD 1.250.
        case full
        /// Rounded to whole units, for chart labels where cents are noise.
        case whole
    }

    func string(_ money: Money, _ precision: Precision = .full) -> String {
        decimal(money).formatted(style(precision))
    }

    /// Like `string`, with an explicit plus so gains and losses read apart without colour.
    func signed(_ money: Money, _ precision: Precision = .full) -> String {
        decimal(money).formatted(style(precision).sign(strategy: .always(showZero: false)))
    }

    /// The formatted amount cut into pieces, so the big number can set its symbol and
    /// cents smaller while the locale still decides their order.
    func pieces(_ money: Money) -> [Piece] {
        let text = decimal(money).formatted(style(.full).attributed)
        return text.runs.map { run in
            let value = String(text[run.range].characters)
            if run.numberSymbol == .currency { return Piece(text: value, role: .symbol) }
            if run.numberSymbol == .decimalSeparator || run.numberPart == .fraction {
                return Piece(text: value, role: .fraction)
            }
            return Piece(text: value, role: .whole)
        }
    }

    struct Piece: Hashable, Sendable {
        enum Role: Sendable { case symbol, whole, fraction }
        let text: String
        let role: Role
    }

    private func decimal(_ money: Money) -> Decimal {
        Decimal(money.minor) / Decimal(currency.minorPerMajor)
    }

    private func style(_ precision: Precision) -> Decimal.FormatStyle.Currency {
        Decimal.FormatStyle.Currency(code: currency.code, locale: locale)
            .presentation(.narrow)
            .precision(.fractionLength(precision == .full ? currency.fractionDigits : 0))
    }
}

extension MoneyFormat {
    /// The number pad's running text: exactly the decimals typed so far, grouped for the locale.
    func typing(_ entry: AmountEntry) -> [Piece] {
        guard !entry.isAdding else { return pieces(entry.total) }
        let halves = entry.typed.split(separator: ".", omittingEmptySubsequences: false)
        let whole = (halves.first.flatMap { Int($0) } ?? 0).formatted(.number.locale(locale))
        let point = locale.decimalSeparator ?? "."
        var number = [Piece(text: whole, role: .whole)]
        if halves.count > 1 { number.append(Piece(text: point + halves[1], role: .fraction)) }

        let sample = pieces(Money(currency.minorPerMajor))
        let symbol = sample.filter { $0.role == .symbol }
        return sample.first?.role == .symbol ? symbol + number : number + symbol
    }
}
