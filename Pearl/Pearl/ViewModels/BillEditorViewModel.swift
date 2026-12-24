import Foundation
import Observation

struct BillEditorContext: Hashable, Sendable {
    let money: MoneyFormat
    let month: MonthKey
}

@MainActor
@Observable
final class BillEditorViewModel: EditorModel {
    let repository: any LedgerRepository
    let editingID: UUID?
    var state: LoadState<BillEditorContext> = .loading
    var saveFailed = false
    var isSaving = false

    var name = ""
    var entry = AmountEntry(currency: .usd)
    var dueDay: Int
    var isPaid = false

    private let clock: AppClock
    private var bill: Bill?
    private var payment: Transaction?

    init(repository: any LedgerRepository, clock: AppClock, editing id: UUID? = nil) {
        self.repository = repository
        self.clock = clock
        editingID = id
        dueDay = clock.today.day
    }

    var isEditing: Bool { editingID != nil }
    var canSave: Bool { !name.trimmed.isEmpty && !entry.isZero && state.value != nil }
    var dueDate: Day { clock.today.monthKey.day(clamping: dueDay) }
    /// True when this month is too short for the chosen day.
    var isDueDayClamped: Bool { dueDate.day != dueDay }

    func state(for ledger: Ledger) -> LoadState<BillEditorContext> {
        let month = clock.today.monthKey
        entry = AmountEntry(currency: ledger.currency)
        if let editingID {
            guard let found = ledger.bill(editingID) else { return .empty }
            bill = found
            name = found.name
            entry = AmountEntry(currency: ledger.currency, amount: found.amount)
            dueDay = found.dueDay
            payment = ledger.payment(of: found, in: month)
            isPaid = payment != nil
        }
        return .loaded(BillEditorContext(money: MoneyFormat(currency: ledger.currency), month: month))
    }

    func save() async -> Bool {
        await saveOnce(write)
    }

    private func write() async -> Bool {
        guard canSave else { return false }
        var edited = bill ?? Bill(name: "", amount: .zero, dueDay: dueDay)
        edited.name = name.trimmed
        edited.amount = entry.total
        edited.dueDay = dueDay
        guard await store(.saveBill(edited)) else { return false }
        // Remembered so that retrying a failed payment does not add the bill twice.
        bill = edited
        return await storePayment(for: edited)
    }

    func delete() async -> Bool {
        guard let bill else { return false }
        return await store(.removeBill(bill.id))
    }

    private func storePayment(for bill: Bill) async -> Bool {
        if isPaid, payment == nil {
            return await store(.saveTransaction(Transaction(
                kind: .expense, amount: bill.amount, categoryID: nil, note: bill.name,
                day: min(dueDate, clock.today), createdAt: clock.now(), billID: bill.id
            )))
        }
        if !isPaid, let payment {
            return await store(.removeTransaction(payment.id))
        }
        return true
    }
}
