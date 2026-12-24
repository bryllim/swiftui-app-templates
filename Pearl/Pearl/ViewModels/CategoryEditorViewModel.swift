import Foundation
import Observation

struct CategoryEditorContext: Hashable, Sendable {
    let money: MoneyFormat
    let month: MonthKey
    let today: Day
    let entries: [TransactionItem]
    let limit: Money
    let spent: Money
    /// Same category last month, as a guide for setting the limit.
    let spentLastMonth: Money

    var left: Money { limit - spent }
    var isOver: Bool { limit > .zero && left.isNegative }
}

@MainActor
@Observable
final class CategoryEditorViewModel: EditorModel {
    let repository: any LedgerRepository
    let editingID: UUID?
    var state: LoadState<CategoryEditorContext> = .loading
    var saveFailed = false
    var isSaving = false

    /// An existing category opens to be read. A new one has nothing to read, so it opens as a form.
    var isChanging: Bool
    var name = ""
    var symbol = "other"
    var entry = AmountEntry(currency: .usd)

    private let clock: AppClock
    private var category: Category?

    init(repository: any LedgerRepository, clock: AppClock, editing id: UUID? = nil) {
        self.repository = repository
        self.clock = clock
        editingID = id
        isChanging = id == nil
    }

    var isEditing: Bool { editingID != nil }
    var canSave: Bool { !name.trimmed.isEmpty && state.value != nil }
    /// "Everything else" catches what other categories leave behind, so it stays.
    var canDelete: Bool { category.map { !$0.isOther } ?? false }

    func state(for ledger: Ledger) -> LoadState<CategoryEditorContext> {
        let month = clock.today.monthKey
        let money = MoneyFormat(currency: ledger.currency)
        guard let editingID else {
            entry = AmountEntry(currency: ledger.currency)
            return .loaded(CategoryEditorContext(
                money: money, month: month, today: clock.today, entries: [], limit: .zero, spent: .zero, spentLastMonth: .zero
            ))
        }
        guard let found = ledger.category(editingID) else { return .empty }
        category = found
        name = found.name
        symbol = found.symbol
        entry = AmountEntry(currency: ledger.currency, amount: ledger.plan(for: month).limits[found.id] ?? .zero)

        let everyday = ledger.transactions.filter { $0.categoryID == found.id && $0.isEveryday }
        let thisMonth = everyday.filter { $0.day.monthKey == month }
        let lastMonth = everyday.filter { $0.day.monthKey == month.adding(months: -1) }
        return .loaded(CategoryEditorContext(
            money: money,
            month: month,
            today: clock.today,
            entries: TransactionItem.items(thisMonth, in: ledger),
            limit: entry.total,
            spent: thisMonth.total(\.spending),
            spentLastMonth: lastMonth.total(\.spending)
        ))
    }

    func save() async -> Bool {
        await saveOnce(write)
    }

    private func write() async -> Bool {
        guard canSave else { return false }
        var edited = category ?? Category(name: "", symbol: symbol)
        edited.name = name.trimmed
        edited.symbol = symbol
        return await store(.saveCategory(edited, limit: entry.total, month: clock.today.monthKey))
    }

    func delete() async -> Bool {
        guard canDelete, let category else { return false }
        return await store(.removeCategory(category.id))
    }
}
