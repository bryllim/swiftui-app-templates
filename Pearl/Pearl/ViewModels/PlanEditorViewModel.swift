import Foundation
import Observation

struct PlanEditorContext: Hashable, Sendable {
    let month: MonthKey
    let bills: Money
    let dayCount: Int
}

/// Sets what the month brings in, what is kept back, and the currency.
@MainActor
@Observable
final class PlanEditorViewModel: EditorModel {
    enum Field: Hashable, Sendable { case income, setAside }

    let repository: any LedgerRepository
    var state: LoadState<PlanEditorContext> = .loading
    var saveFailed = false
    var isSaving = false

    var field = Field.income
    private(set) var income = AmountEntry(currency: .usd)
    private(set) var setAside = AmountEntry(currency: .usd)
    private(set) var currency = Currency.usd

    private let clock: AppClock
    private var storedCurrency = Currency.usd

    init(repository: any LedgerRepository, clock: AppClock) {
        self.repository = repository
        self.clock = clock
    }

    func state(for ledger: Ledger) -> LoadState<PlanEditorContext> {
        let month = clock.today.monthKey
        let plan = ledger.plan(for: month)
        storedCurrency = ledger.currency
        currency = ledger.currency
        income = AmountEntry(currency: currency, amount: plan.income)
        setAside = AmountEntry(currency: currency, amount: plan.setAside)
        let outlook = MonthOutlook(ledger: ledger, month: month, today: clock.today)
        return .loaded(PlanEditorContext(
            month: month, bills: outlook.billsPaid + outlook.billsToCome, dayCount: month.dayCount
        ))
    }

    var money: MoneyFormat { MoneyFormat(currency: currency) }
    var changesCurrency: Bool { currency != storedCurrency }
    var canSave: Bool { !income.isZero && state.value != nil }

    /// What an even day comes to under the plan as typed. Hidden while the currency is changing,
    /// since the bills are still in the old one until it is saved.
    var evenDay: Money? {
        guard let context = state.value, !changesCurrency, !income.isZero else { return nil }
        return (income.total - setAside.total - context.bills).share(over: context.dayCount)
    }

    @discardableResult
    func press(_ key: AmountEntry.Key) -> Bool {
        switch field {
        case .income: income.press(key)
        case .setAside: setAside.press(key)
        }
    }

    /// Keeps the figures as typed: 2,860 dollars becomes 2,860 pesos.
    func choose(_ newCurrency: Currency) {
        let relabelled = { (entry: AmountEntry, from: Currency) -> AmountEntry in
            let major = entry.total.minor / from.minorPerMajor
            let minor = entry.total.minor % from.minorPerMajor * newCurrency.minorPerMajor / from.minorPerMajor
            return AmountEntry(currency: newCurrency, amount: Money(major * newCurrency.minorPerMajor + minor))
        }
        income = relabelled(income, currency)
        setAside = relabelled(setAside, currency)
        currency = newCurrency
    }

    func save() async -> Bool {
        await saveOnce(write)
    }

    private func write() async -> Bool {
        guard canSave else { return false }
        if changesCurrency {
            guard await store(.setCurrency(currency)) else { return false }
        }
        return await store(.setMonth(clock.today.monthKey, income: income.total, setAside: setAside.total))
    }
}
