import Foundation
import Testing
@testable import Pearl

@Suite("Money")
struct MoneyTests {
    private let us = Locale(identifier: "en_US")

    @Test("Shares never add up to more than there is", arguments: [1, 3, 7, 28, 31])
    func sharesRoundDown(days: Int) {
        for amount in [0, 1, 99, 10_000, 122_442] {
            let share = Money(amount).share(over: days)
            #expect(share.minor * days <= amount)
            #expect((share.minor + 1) * days > amount)
        }
    }

    @Test("A negative pool also rounds down, so it is never understated")
    func negativeShare() {
        #expect(Money(-100).share(over: 3) == Money(-34))
        #expect(Money(-99).share(over: 3) == Money(-33))
    }

    @Test("Sharing over no days leaves the amount alone")
    func zeroDays() { #expect(Money(500).share(over: 0) == Money(500)) }

    @Test("Each currency shows its own number of decimals")
    func formatting() {
        #expect(MoneyFormat(currency: .usd, locale: us).string(Money(123_450)) == "$1,234.50")
        #expect(MoneyFormat(currency: Currency("JPY"), locale: us).string(Money(1_234)) == "¥1,234")
        #expect(MoneyFormat(currency: Currency("KWD"), locale: us).string(Money(1_250)).contains("1.250"))
        #expect(MoneyFormat(currency: .usd, locale: us).string(Money(-5)) == "-$0.05")
        #expect(MoneyFormat(currency: .usd, locale: us).signed(Money(480)) == "+$4.80")
    }

    @Test("The locale decides where the symbol goes")
    func piecesFollowLocale() {
        let german = MoneyFormat(currency: Currency("EUR"), locale: Locale(identifier: "de_DE"))
        #expect(german.pieces(Money(1_999)).map(\.text).joined() == german.string(Money(1_999)))
        #expect(german.pieces(Money(1_999)).last?.role == .symbol)
        #expect(MoneyFormat(currency: .usd, locale: us).pieces(Money(1_999)).first?.role == .symbol)
    }

    @Test("Money is stored as a bare integer")
    func coding() throws {
        #expect(String(data: try JSONEncoder().encode([Money(480)]), encoding: .utf8) == "[480]")
    }
}

@Suite("Number pad")
struct AmountEntryTests {
    private func typed(_ keys: [AmountEntry.Key], currency: Currency = .usd) -> AmountEntry {
        var entry = AmountEntry(currency: currency)
        keys.forEach { entry.press($0) }
        return entry
    }

    /// `#expect` cannot call mutating methods itself.
    private func press(_ key: AmountEntry.Key, on entry: inout AmountEntry) -> Bool { entry.press(key) }

    @Test("Whole units come first, cents only after the point")
    func decimals() {
        #expect(typed([.digit(4)]).total == Money(400))
        #expect(typed([.digit(4), .decimal, .digit(5)]).total == Money(450))
        #expect(typed([.digit(4), .decimal, .digit(0), .digit(5)]).total == Money(405))
        #expect(typed([.decimal, .digit(5)]).total == Money(50))
    }

    @Test("A third decimal is refused, unless the currency has one")
    func decimalLimit() {
        var dollars = typed([.digit(1), .decimal, .digit(2), .digit(3)])
        #expect(press(.digit(4), on: &dollars) == false)
        #expect(dollars.total == Money(123))
        #expect(typed([.digit(1), .decimal, .digit(2), .digit(3), .digit(4)], currency: Currency("KWD")).total == Money(1_234))
    }

    @Test("Yen have no decimal point")
    func yen() {
        var entry = typed([.digit(4), .digit(0), .digit(0)], currency: Currency("JPY"))
        #expect(press(.decimal, on: &entry) == false)
        #expect(entry.total == Money(400))
    }

    @Test("Plus adds amounts up, and delete steps back into them")
    func adding() {
        var entry = typed([.digit(1), .digit(2), .decimal, .digit(5), .plus, .digit(4)])
        #expect(entry.total == Money(1_650))
        entry.press(.delete)
        #expect(entry.total == Money(1_250))
        entry.press(.delete)
        #expect(!entry.isAdding)
        #expect(entry.typed == "12.50")
    }

    @Test("Clear empties everything, and says so when there is nothing to clear")
    func clear() {
        var entry = typed([.digit(9), .plus, .digit(1)])
        #expect(press(.clear, on: &entry) == true)
        #expect(entry.isZero)
        #expect(press(.clear, on: &entry) == false)
        #expect(press(.delete, on: &entry) == false)
    }

    @Test("Editing starts from the stored amount", arguments: [1, 5, 50, 480, 1_000, 123_456])
    func roundTrip(minor: Int) {
        for code in ["USD", "JPY", "KWD"] {
            #expect(AmountEntry(currency: Currency(code), amount: Money(minor)).total == Money(minor))
        }
    }

    @Test("Absurdly long amounts stop growing")
    func lengthLimit() {
        var entry = typed(Array(repeating: .digit(9), count: 8))
        #expect(press(.digit(9), on: &entry) == false)
    }
}
