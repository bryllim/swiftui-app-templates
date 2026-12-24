import Foundation

/// Ready-made repositories for previews and for the `-state` launch argument.
enum PreviewJournal {
    static let entries = SeedJournal.entries(clock: .live).sorted(by: Entry.newestFirst)

    static let draft = Draft(
        text: "The man in the lift was carrying one tulip, upside down, and nobody said a word about it.",
        mood: .tender, tags: ["work"], prompt: PromptDeck.standard[0]
    )

    static func repository(_ behaviour: MockJournalRepository.Behaviour = .normal) -> MockJournalRepository {
        MockJournalRepository(entries, behaviour: behaviour)
    }

    static func empty() -> MockJournalRepository { MockJournalRepository() }
}
