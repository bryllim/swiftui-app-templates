import Foundation

/// A form in a sheet: loads the ledger once to fill itself in, then saves one change.
/// Its `.empty` state means the thing being edited was removed in the meantime.
@MainActor
protocol EditorModel: LedgerScreenModel {
    var saveFailed: Bool { get set }
    /// True from the first tap on save, and still true once saved.
    var isSaving: Bool { get set }
}

extension EditorModel {
    /// The form is still on screen while it slides away, so a quick second tap must not save again.
    func saveOnce(_ save: () async -> Bool) async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        let isStored = await save()
        isSaving = isStored
        return isStored
    }

    /// Returns whether it was stored. On failure the form stays open with everything typed intact.
    func store(_ change: LedgerChange) async -> Bool {
        saveFailed = false
        do {
            try await repository.apply(change)
            return true
        } catch {
            saveFailed = true
            return false
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
