import Foundation
import Observation

/// The two places the app has. Everything else opens over them.
enum Place: String, CaseIterable, Sendable { case pages, patterns }

/// Where a new page grows from.
enum PageOrigin: Hashable, Sendable {
    case button
    /// Pulled down from the top of the stack, this far.
    case pull(Double)
}

/// What is open over the current place.
enum Overlay: Hashable, Identifiable, Sendable {
    case compose(DraftTarget, prompt: String?)
    case reader(ReaderScope)
    case search
    /// Asks before leaving a damaged journal behind.
    case startOver
    var id: Self { self }
}

/// Something that was removed and can still be put back.
enum Removed: Equatable, Sendable {
    case entry(Entry)
    case draft(Draft, DraftTarget)
}

/// Moves between screens, and holds on to whatever was last deleted until the offer to undo lapses.
@MainActor
@Observable
final class RootViewModel {
    var place: Place
    var overlay: Overlay?
    private(set) var removed: Removed?
    /// The entry that has just been kept, so its sheet can glow for a moment.
    private(set) var freshEntry: UUID?
    private(set) var notice: String?
    private(set) var origin = PageOrigin.button
    /// A search that a page was opened from, to go back to.
    private var behind: Overlay?

    private let repository: any JournalRepository
    private let undoWindow: Duration
    private var expiry: Task<Void, Never>?

    init(repository: any JournalRepository, place: Place = .pages, undoWindow: Duration = .seconds(7)) {
        self.repository = repository
        self.place = place
        self.undoWindow = undoWindow
    }

    func write(prompt: String? = nil, from origin: PageOrigin = .button) {
        self.origin = origin
        overlay = .compose(.newPage, prompt: prompt)
    }

    func edit(_ entry: Entry) {
        origin = .button
        overlay = .compose(.entry(entry.id), prompt: nil)
    }

    func read(_ scope: ReaderScope) {
        origin = .button
        behind = overlay == .search ? .search : nil
        overlay = .reader(scope)
    }

    func search() {
        origin = .button
        overlay = .search
    }

    func askToStartOver() {
        origin = .button
        overlay = .startOver
    }

    func closeOverlay() {
        overlay = behind
        behind = nil
    }

    private func goHome() {
        behind = nil
        overlay = nil
    }

    func didKeep(_ entry: Entry, isNew: Bool) {
        goHome()
        freshEntry = entry.id
        if isNew { place = .pages }
    }

    func freshEntrySettled() { freshEntry = nil }

    func delete(_ entry: Entry) async {
        do {
            try await repository.delete(id: entry.id)
            // An edit left half-done would otherwise outlive the page it belonged to.
            try? await repository.discardDraft(for: .entry(entry.id))
            goHome()
            offer(.entry(entry))
        } catch {
            say("Couldn’t delete that page. It’s still here.")
        }
    }

    func didThrowAway(_ draft: Draft, target: DraftTarget) {
        goHome()
        if !draft.isBlank { offer(.draft(draft, target)) }
    }

    func undo() async {
        guard let removed else { return }
        do {
            switch removed {
            case .entry(let entry):
                try await repository.save(entry)
                freshEntry = entry.id
            case .draft(let draft, let target):
                try await repository.saveDraft(draft, for: target)
            }
            dismissNotice()
        } catch {
            say("Couldn’t put it back. Try again.", keeping: removed)
        }
    }

    func dismissNotice() {
        expiry?.cancel()
        removed = nil
        notice = nil
    }

    private func offer(_ item: Removed) {
        removed = item
        switch item {
        case .entry: notice = "Page deleted"
        case .draft: notice = "Draft deleted"
        }
        expireLater()
    }

    private func say(_ message: String, keeping item: Removed? = nil) {
        notice = message
        removed = item
        expireLater()
    }

    private func expireLater() {
        expiry?.cancel()
        expiry = Task { [undoWindow] in
            try? await Task.sleep(for: undoWindow)
            guard !Task.isCancelled else { return }
            removed = nil
            notice = nil
        }
    }
}
