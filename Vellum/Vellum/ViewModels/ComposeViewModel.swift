import Foundation
import Observation

/// Writing one page, new or old.
///
/// `state` is the page: `.empty` is a blank sheet, `.loaded` is one with something on it. Every
/// change is handed to the repository as a draft straight away.
@MainActor
@Observable
final class ComposeViewModel {
    enum Step: Equatable { case write, chooseMood, trim, keep }

    let target: DraftTarget
    private(set) var state: LoadState<Draft> = .loading
    private(set) var knownTags: [String] = []
    /// Set when keeping the page failed. The words are still on screen and in the draft.
    private(set) var keepFailure: JournalFailure?
    private(set) var draftFailure: JournalFailure?
    private(set) var isKeeping = false
    /// Set once the page is kept or thrown away. The keyboard can still commit an autocorrection while
    /// the sheet slides off, and that must not bring the draft back to life.
    private var isFinished = false

    private let repository: any JournalRepository
    private let clock: JournalClock
    private let blankPage: Draft
    private var original: Entry?
    private var unsaved: Draft?
    private var autosave: Task<Void, Never>?

    init(
        target: DraftTarget = .newPage, prompt: String? = nil,
        repository: any JournalRepository, clock: JournalClock = .live
    ) {
        self.target = target
        self.repository = repository
        self.clock = clock
        blankPage = Draft(prompt: prompt)
    }

    var draft: Draft { state.value ?? blankPage }
    var isEditing: Bool { target != .newPage }

    /// What the main button would do next. It always says so, so nobody has to guess why it won't save.
    var nextStep: Step {
        if draft.trimmedText.isEmpty { return .write }
        if draft.room.isOverfull { return .trim }
        return draft.mood == nil ? .chooseMood : .keep
    }

    var hasUnkeptChanges: Bool {
        guard let original else { return !draft.isBlank }
        return draft != Draft(original)
    }

    func load() async {
        state = .loading
        do {
            let entries = try await repository.entries()
            knownTags = TagName.ranked(in: entries)
            let stored = try await repository.draft(for: target)
            if case .entry(let id) = target {
                guard let entry = entries.first(where: { $0.id == id }) else { throw JournalFailure.missing }
                original = entry
                state = .loaded(stored ?? Draft(entry))
            } else if let stored, !stored.isBlank {
                state = .loaded(stored)
            } else {
                state = .empty
            }
        } catch is CancellationError {
            return
        } catch {
            state = .failed(JournalFailure(error))
        }
    }

    // MARK: Writing

    func write(_ text: String) { change { $0.text = text } }
    func choose(_ mood: Mood) { change { $0.mood = mood } }
    func addTag(_ raw: String) { change { $0.tags = TagName.add(raw, to: $0.tags) } }

    func toggleTag(_ tag: String) {
        change { draft in
            if draft.tags.contains(tag) {
                draft.tags.removeAll { $0 == tag }
            } else {
                draft.tags = TagName.add(tag, to: draft.tags)
            }
        }
    }

    func dropPrompt() { change { $0.prompt = nil } }

    private func change(_ edit: (inout Draft) -> Void) {
        guard !isKeeping, !isFinished, !state.isLoading, state.failure == nil else { return }
        var next = draft
        edit(&next)
        guard next != draft else { return }
        keepFailure = nil
        state = .loaded(next)
        unsaved = next
        startAutosave()
    }

    /// Latest wins: while one write is in flight newer versions replace each other in `unsaved`, so a
    /// fast typist costs a handful of writes rather than one per letter, and nothing waits on a timer.
    private func startAutosave() {
        guard autosave == nil else { return }
        autosave = Task {
            while let next = unsaved {
                unsaved = nil
                do {
                    try await repository.saveDraft(next, for: target)
                    draftFailure = nil
                } catch {
                    draftFailure = JournalFailure(error)
                }
            }
            autosave = nil
        }
    }

    /// Resolves once everything typed so far is stored.
    func settle() async { await autosave?.value }

    // MARK: Finishing

    /// Turns the draft into an entry. Returns nil, with the draft intact, if it couldn't be saved.
    func keep() async -> Entry? {
        guard draft.canBeKept, let mood = draft.mood, !isKeeping else { return nil }
        isKeeping = true
        keepFailure = nil
        defer { isKeeping = false }
        await settle()

        var entry = original ?? Entry(
            id: draft.id, text: draft.trimmedText, mood: mood, tags: draft.tags, prompt: draft.prompt,
            createdAt: clock.now(), timeZone: clock.timeZone()
        )
        if original != nil, hasUnkeptChanges {
            entry.text = draft.trimmedText
            entry.mood = mood
            entry.tags = draft.tags
            entry.prompt = draft.prompt
            entry.editedAt = clock.now()
        }
        do {
            try await repository.save(entry)
        } catch {
            keepFailure = JournalFailure(error)
            return nil
        }
        isFinished = true
        // The page is safe by now. A leftover draft is untidy, not a loss, so it isn't reported.
        try? await repository.discardDraft(for: target)
        return entry
    }

    /// Leaving without keeping. Real writing stays as a draft; a blank or untouched page leaves nothing.
    func setAside() async {
        await settle()
        if !hasUnkeptChanges { try? await repository.discardDraft(for: target) }
    }

    /// Returns what was thrown away so it can be offered back.
    func throwAway() async -> Draft? {
        let thrown = draft
        await settle()
        do {
            try await repository.discardDraft(for: target)
            isFinished = true
            return thrown
        } catch {
            draftFailure = JournalFailure(error)
            return nil
        }
    }
}
