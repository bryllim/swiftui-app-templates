import Foundation
import Observation

/// What the add and edit sheet needs around the fields themselves.
struct TransactionEditorContext: Hashable, Sendable {
    /// Something bought often enough to offer in one tap.
    struct Repeat: Identifiable, Hashable, Sendable {
        let note: String
        let amount: Money
        let categoryID: UUID
        let symbol: String
        var id: String { note }
    }

    let money: MoneyFormat
    let categories: [Category]
    let repeats: [Repeat]
}

/// What saving would do to the daily number, shown while typing.
enum SpendingForecast: Hashable, Sendable {
    case leavesToday(Money)
    case pastToday(Money)
    case monthOver(Money)
}

@MainActor
@Observable
final class TransactionEditorViewModel: EditorModel {
    let repository: any LedgerRepository
    let editingID: UUID?
    var state: LoadState<TransactionEditorContext> = .loading
    var saveFailed = false
    var isSaving = false

    var kind = Transaction.Kind.expense
    var entry = AmountEntry(currency: .usd)
    var categoryID: UUID?
    var note = ""
    var day: Day

    private let clock: AppClock
    private var ledger: Ledger?
    private var original: Transaction?

    init(repository: any LedgerRepository, clock: AppClock, editing id: UUID? = nil) {
        self.repository = repository
        self.clock = clock
        editingID = id
        day = clock.today
    }

    var isEditing: Bool { editingID != nil }
    /// Bill payments keep their link, so only the amount, note and date can change.
    var isBillPayment: Bool { original?.billID != nil }
    var today: Day { clock.today }
    var canSave: Bool { !entry.isZero && state.value != nil }

    func state(for ledger: Ledger) -> LoadState<TransactionEditorContext> {
        self.ledger = ledger
        if let editingID {
            guard let transaction = ledger.transaction(editingID) else { return .empty }
            fill(from: transaction, currency: ledger.currency)
        } else {
            entry = AmountEntry(currency: ledger.currency)
        }
        return .loaded(TransactionEditorContext(
            money: MoneyFormat(currency: ledger.currency),
            categories: ledger.categories,
            repeats: isEditing ? [] : Self.repeats(in: ledger, today: clock.today)
        ))
    }

    func use(_ suggestion: TransactionEditorContext.Repeat) {
        guard let currency = ledger?.currency else { return }
        entry = AmountEntry(currency: currency, amount: suggestion.amount)
        note = suggestion.note
        categoryID = suggestion.categoryID
        kind = .expense
    }

    /// The daily number as it would be after saving. Nil until there is an amount,
    /// and for days outside the current month, which cannot move it.
    var forecast: SpendingForecast? {
        guard let ledger, !entry.isZero, day.monthKey == clock.today.monthKey else { return nil }
        let after = MonthOutlook(
            ledger: ledger.applying(.saveTransaction(draft)), month: clock.today.monthKey, today: clock.today
        )
        if after.pace == .over { return .monthOver(after.leftThisMonth.magnitude) }
        return after.leftToday.isNegative ? .pastToday(after.leftToday.magnitude) : .leavesToday(after.leftToday)
    }

    func save() async -> Bool {
        await saveOnce(write)
    }

    private func write() async -> Bool {
        guard canSave else { return false }
        return await store(.saveTransaction(draft))
    }

    /// Returns what was deleted so it can be offered back.
    func delete() async -> Transaction? {
        guard let original else { return nil }
        return await store(.removeTransaction(original.id)) ? original : nil
    }

    private var draft: Transaction {
        let category = kind == .income || isBillPayment ? nil : categoryID ?? Category.otherID
        return Transaction(
            id: original?.id ?? UUID(),
            kind: kind,
            amount: entry.total,
            categoryID: category,
            note: note.trimmed,
            day: day,
            createdAt: original?.createdAt ?? clock.now(),
            billID: original?.billID
        )
    }

    private func fill(from transaction: Transaction, currency: Currency) {
        original = transaction
        kind = transaction.kind
        entry = AmountEntry(currency: currency, amount: transaction.amount)
        categoryID = transaction.categoryID
        note = transaction.note
        day = transaction.day
    }

    /// The things bought most often over the last two months, at their latest price.
    private static func repeats(in ledger: Ledger, today: Day) -> [TransactionEditorContext.Repeat] {
        let since = today.adding(days: -60)
        let recent = ledger.transactions.filter {
            $0.kind == .expense && $0.billID == nil && !$0.note.isEmpty && $0.day >= since
        }
        return Dictionary(grouping: recent, by: \.note)
            .filter { $0.value.count > 2 }
            .sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }
            .prefix(3)
            .compactMap { note, entries in
                guard let latest = entries.max(by: { ($0.day, $0.createdAt) < ($1.day, $1.createdAt) }),
                      let category = ledger.category(latest.categoryID) else { return nil }
                return .init(note: note, amount: latest.amount, categoryID: category.id, symbol: category.symbol)
            }
    }
}
