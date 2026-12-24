import Foundation
import Observation

/// The short message that rises over the tab bar, sometimes with a way back.
@MainActor
@Observable
final class NoticeViewModel {
    struct Notice: Identifiable, Hashable, Sendable {
        let id = UUID()
        let text: String
        /// What the message is about, when it can be long. Shown before `text` and shortened to fit.
        var subject: String?
        var removed: Transaction?
        var canUndo: Bool { removed != nil }
        var sentence: String { [subject, text].compactMap(\.self).joined(separator: " ") }
    }

    private(set) var notice: Notice?
    private let repository: any LedgerRepository

    init(repository: any LedgerRepository) {
        self.repository = repository
    }

    func say(_ text: String) { notice = Notice(text: text) }

    func offerUndo(of transaction: Transaction) {
        let name = transaction.note.trimmed.isEmpty ? "Entry" : transaction.note.trimmed
        notice = Notice(text: "deleted", subject: name, removed: transaction)
    }

    func undo() async {
        guard let removed = notice?.removed else { return }
        do {
            try await repository.apply(.saveTransaction(removed))
            notice = nil
        } catch {
            // Keep the undo on offer: the entry only exists here now.
            notice = Notice(text: "That didn't come back. Try again?", removed: removed)
        }
    }

    /// Only clears the notice it was asked about, so a newer one is not cut short.
    func dismiss(_ id: Notice.ID) {
        if notice?.id == id { notice = nil }
    }
}
