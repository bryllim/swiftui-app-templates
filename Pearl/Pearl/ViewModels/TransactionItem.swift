import Foundation

/// A transaction with the names it needs to be shown.
struct TransactionItem: Identifiable, Hashable, Sendable {
    let transaction: Transaction
    let title: String
    /// Nil when it would only repeat the title.
    let subtitle: String?
    let symbol: String

    var id: UUID { transaction.id }

    init(_ transaction: Transaction, in ledger: Ledger) {
        self.transaction = transaction
        let source: String
        if transaction.billID != nil {
            source = "Bill"
            symbol = "bill"
        } else if transaction.kind == .income {
            source = "Income"
            symbol = "income"
        } else {
            let category = ledger.category(transaction.categoryID) ?? .other
            source = transaction.kind == .refund ? "\(category.name), refund" : category.name
            symbol = category.symbol
        }
        let note = transaction.note.trimmingCharacters(in: .whitespacesAndNewlines)
        title = note.isEmpty ? source : note
        subtitle = note.isEmpty ? nil : source
    }

    /// Newest first.
    static func items(_ transactions: [Transaction], in ledger: Ledger) -> [TransactionItem] {
        transactions
            .sorted { ($0.day, $0.createdAt) > ($1.day, $1.createdAt) }
            .map { TransactionItem($0, in: ledger) }
    }
}
