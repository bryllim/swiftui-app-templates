import Foundation

/// Everything the app is wired to. The one place that decides which implementations are real.
struct Journal: Sendable {
    var repository: any JournalRepository
    var clock: JournalClock = .live
    var promptMemory: any PromptMemory = StoredPromptMemory()

    /// To ship without sample pages, drop the `firstPages` argument.
    static func live() -> Journal {
        Journal(repository: FileJournalRepository(directory: FileJournalRepository.defaultDirectory) {
            SeedJournal.entries(clock: .live)
        })
    }

    /// For previews: in memory, forgetting everything.
    static func sample(_ repository: any JournalRepository) -> Journal {
        Journal(repository: repository, promptMemory: ForgetfulPromptMemory())
    }
}
