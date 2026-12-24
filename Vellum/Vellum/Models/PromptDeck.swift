import Foundation

/// The question of the day. Everyone's deck is the same, the day decides the card, and each swap
/// moves to a card not yet seen that day.
struct PromptDeck: Sendable {
    let prompts: [String]

    init(prompts: [String] = PromptDeck.standard) { self.prompts = prompts }

    /// Neighbouring days take neighbouring cards; a swap jumps further along. The jump shares no
    /// factor with the deck size, so swapping visits every card before any comes round again.
    func prompt(for day: LocalDay, swaps: Int) -> String {
        guard !prompts.isEmpty else { return "" }
        let jump = [7, 5, 3].first { !prompts.count.isMultiple(of: $0) } ?? 1
        let index = (day.ordinal + swaps * jump) % prompts.count
        return prompts[index < 0 ? index + prompts.count : index]
    }

    static let standard = [
        "What did you notice today that nobody else did?",
        "What are you putting off, and what is it putting off in you?",
        "Who crossed your mind for no reason?",
        "What was the best thing you ate, and where were you standing?",
        "What would you tell this morning’s you?",
        "What sound will you remember from today?",
        "What did you nearly say?",
        "Where did the time go between lunch and dark?",
        "What’s lighter than it was last week?",
        "What did your hands do today?",
        "What made you laugh, even slightly?",
        "What are you pretending not to know?",
        "What was the weather like, inside and out?",
        "Which small thing went right?",
        "What did you change your mind about?",
        "What’s on the floor of your room?",
        "Who was kind, and did you say so?",
        "What are you looking forward to, however silly?",
        "What did you overhear?",
        "What took longer than it should have?",
        "What would you keep from today if you could keep one minute?",
        "What’s the last thing you fixed?",
        "What do you wish someone would ask you?"
    ]
}
