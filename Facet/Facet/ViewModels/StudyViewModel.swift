import Foundation
import Observation

@MainActor
@Observable
final class StudyViewModel {
    enum Phase: Hashable { case question, answer }
    /// Where a session opens. Anything but the question is for previews and pictures.
    enum Opening: String, Sendable { case question, answer, finish }

    private(set) var state = LoadState<StudySession>.loading
    private(set) var summary: StudySummary?
    private(set) var phase = Phase.question
    private(set) var canUndo = false
    private(set) var stone: StoneChoice
    private(set) var deckName = ""
    /// Set when an answer could not be saved. The card stays where it was.
    private(set) var problem: LoadFailure?
    private(set) var mode = StudyMode.recall
    /// The ways this deck can be asked. Listening is left out where there is no voice for it.
    private(set) var modes: [StudyMode] = [.recall, .choose, .type]
    private(set) var verdict: StudyVerdict?
    private(set) var isSpeaking = false

    let deckID: Deck.ID
    private let repository: any LibraryRepository
    private let time: any TimeSource
    private let speaker: any Speaker
    private let scheduler = Scheduler()
    private var clock: DayClock
    private var waiting: [Card] = []
    private var current: Card?
    private var past: [(before: Card, gained: Int, seconds: Double)] = []
    private var shown = Date.distantPast
    private var showing = 0
    private var remembered = 0
    private var firstShare = 0.0
    private var firstKnown = 0
    private var seconds = 0.0
    private var isSaving = false
    private var language: String?
    private var meanings: [Card] = []
    private let opening: Opening
    private let stagedMode: StudyMode?

    /// - Parameter mode: how to ask, if not the way the deck was asked last.
    init(deck: Deck.ID, stone: StoneChoice, repository: any LibraryRepository, time: any TimeSource, speaker: any Speaker,
         opening: Opening = .question, mode: StudyMode? = nil) {
        (deckID, self.stone, self.repository, self.time, self.speaker) = (deck, stone, repository, time, speaker)
        (self.opening, stagedMode) = (opening, mode)
        clock = time.dayClock(rolloverHour: FacetSettings().rolloverHour)
    }

    func load() async {
        guard current == nil, summary == nil else { return }
        do {
            let library = try await repository.library()
            guard let deck = library.deck(deckID) else { throw RepositoryError.deckMissing }
            clock = time.dayClock(rolloverHour: library.settings.rolloverHour)
            let today = DeckToday(deck, in: library, today: clock.day(at: time.now), clock: clock)
            stone = deck.stone
            deckName = deck.name
            (firstKnown, firstShare, meanings) = (deck.knownCount, deck.share, deck.cards)
            language = deck.language.flatMap { speaker.canSpeak($0) ? $0 : nil }
            if language != nil { modes.append(.listen) }
            let asked = stagedMode ?? deck.mode
            mode = modes.contains(asked) ? asked : .recall
            waiting = Self.weave(today.due, today.fresh)
            show(deck)
            if opening == .answer { turn() }
            while opening == .finish, summary == nil, problem == nil, current != nil {
                turn()
                await answer(.good)
            }
        } catch {
            state.fail(error)
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    /// One new card after every three old ones, so that a session is never all strangers.
    private static func weave(_ due: [Card], _ fresh: [Card]) -> [Card] {
        guard !due.isEmpty else { return fresh }
        var out: [Card] = [], fresh = fresh[...]
        for (index, card) in due.enumerated() {
            out.append(card)
            if index % 3 == 2, let next = fresh.popFirst() { out.append(next) }
        }
        return out + fresh
    }

    func turn() {
        guard state.value != nil, phase == .question else { return }
        phase = .answer
    }

    /// Checks what was written, and turns to the answer.
    func type(_ text: String) {
        guard phase == .question, let card = state.value?.card, card.mode == .type else { return }
        let check = AnswerCheck(given: text, answer: card.answer)
        verdict = StudyVerdict(line: Wording.verdict(check.verdict), given: check.given, letters: check.verdict == .exact ? [] : check.letters,
                               suggestion: check.suggestion)
        turn()
    }

    func choose(_ option: String) {
        guard phase == .question, let card = state.value?.card, card.mode == .choose else { return }
        let isRight = option == card.answer
        verdict = StudyVerdict(line: Wording.verdict(isRight ? .exact : .wrong), given: option, letters: [], suggestion: isRight ? .good : .again)
        turn()
    }

    /// Asks another way from this card on, and remembers it for the deck.
    func ask(_ mode: StudyMode) async {
        guard mode != self.mode, modes.contains(mode) else { return }
        self.mode = mode
        if let session = state.value, let current, phase == .question { present(current, left: session.left, share: session.share) }
        let deckID = deckID
        do {
            try await repository.update { library in library.decks[try library.index(of: deckID)].mode = mode }
        } catch {
            // It still holds for this session, which is all that was asked for just now.
            problem = LoadFailure(error)
        }
    }

    /// Whether the word can be heard. It gives the answer away when the word is what is being asked for.
    var canSpeak: Bool {
        guard language != nil, let card = state.value?.card else { return false }
        return phase == .answer || card.mode != .type
    }

    func speak() async {
        guard let language, let current, !isSpeaking else { return }
        isSpeaking = true
        await speaker.speak(current.front, in: language)
        isSpeaking = false
    }

    func leave() { speaker.stop() }

    func answer(_ grade: Grade) async {
        guard phase == .answer, !isSaving, let card = current else { return }
        isSaving = true
        defer { isSaving = false }
        let now = time.now, today = clock.day(at: now)
        let next = scheduler.answer(card, grade, at: now, clock: clock)
        let review = Review(card: card.id, deck: deckID, day: today, grade: grade, wasNew: card.isNew,
                            seconds: min(max(Date().timeIntervalSince(shown), 1), 120))
        let deckID = deckID
        do {
            let deck = try await repository.update { library -> Deck in
                try library.replace(next, in: deckID)
                library.reviews.append(review)
                guard let deck = library.deck(deckID) else { throw RepositoryError.deckMissing }
                return deck
            }
            problem = nil
            seconds += review.seconds
            past.append((card, grade.isRemembered ? 1 : 0, review.seconds))
            canUndo = true
            remembered += grade.isRemembered ? 1 : 0
            // Still in its first steps: it comes back before the session ends.
            if case .review = next.stage {} else { waiting.append(next) }
            show(deck)
        } catch {
            problem = LoadFailure(error)
        }
    }

    /// Puts the last card back exactly as it was before it was answered.
    func undo() async {
        guard !isSaving, let last = past.last else { return }
        isSaving = true
        defer { isSaving = false }
        let deckID = deckID
        do {
            let deck = try await repository.update { library -> Deck in
                try library.replace(last.before, in: deckID)
                if let index = library.reviews.lastIndex(where: { $0.card == last.before.id }) { library.reviews.remove(at: index) }
                guard let deck = library.deck(deckID) else { throw RepositoryError.deckMissing }
                return deck
            }
            problem = nil
            past.removeLast()
            canUndo = !past.isEmpty
            remembered -= last.gained
            seconds -= last.seconds
            waiting.removeAll { $0.id == last.before.id }
            if let current { waiting.insert(current, at: 0) }
            waiting.insert(last.before, at: 0)
            summary = nil
            show(deck)
        } catch {
            problem = LoadFailure(error)
        }
    }

    private func show(_ deck: Deck) {
        let now = time.now
        guard let index = nextIndex(at: now) else {
            current = nil
            let gained = deck.knownCount - firstKnown
            summary = StudySummary(answered: past.count, remembered: remembered, gained: max(0, gained), lost: max(0, -gained),
                                   before: firstShare, share: deck.share, minutes: seconds / 60)
            state = past.isEmpty ? .empty : state
            return
        }
        let card = waiting.remove(at: index)
        current = card
        shown = Date()
        present(card, left: waiting.count + 1, share: deck.share)
    }

    private func present(_ card: Card, left: Int, share: Double) {
        showing += 1
        (phase, verdict) = (.question, nil)
        let waits = scheduler.waits(for: card, at: time.now, clock: clock).mapValues(Wording.wait)
        state = .loaded(StudySession(card: StudyCard(card, mode: mode, among: meanings, waits: waits, showing: showing), left: left, share: share))
    }

    /// Cards whose minutes are up come first, then the rest in order. When only waiting cards are left there is no
    /// sense in making anyone sit through the wait, so the one due soonest is shown early.
    private func nextIndex(at now: Date) -> Int? {
        func due(_ card: Card) -> Date? {
            switch card.stage {
            case .learning(_, let due), .relearning(_, let due): due
            default: nil
            }
        }
        let soonest = waiting.indices.filter { due(waiting[$0]) != nil }
            .min { (due(waiting[$0]) ?? now) < (due(waiting[$1]) ?? now) }
        if let soonest, let ready = due(waiting[soonest]), ready <= now { return soonest }
        if let plain = waiting.firstIndex(where: { due($0) == nil }) { return plain }
        return soonest
    }
}
