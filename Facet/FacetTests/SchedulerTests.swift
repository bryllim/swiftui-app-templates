@testable import Facet
import Foundation
import Testing

struct SchedulerTests {
    private let clock = DayClock(rolloverHour: 4, timeZone: TimeZone(identifier: "Europe/Madrid") ?? .current)
    private let today = Day(2026, 12, 24)
    private var plain: Scheduler { var scheduler = Scheduler(); scheduler.spreadsReviews = false; return scheduler }

    private func time(_ day: Day, hour: Int = 9) -> Date { FixedTime(day, hour: hour, timeZone: clock.timeZone).now }

    private func learned() -> Card {
        let new = Card(front: "volver", back: "to return")
        let once = plain.answer(new, .good, at: time(today), clock: clock)
        return plain.answer(once, .good, at: time(today).addingTimeInterval(600), clock: clock)
    }

    @Test func newCardsGoThroughTheirSteps() {
        let new = Card(front: "ir", back: "to go")
        #expect(plain.waits(for: new, at: time(today), clock: clock)[.again] == .minutes(1))
        #expect(plain.waits(for: new, at: time(today), clock: clock)[.good] == .minutes(10))
        guard case .review(let due) = learned().stage else { Issue.record("Two good answers should finish the steps"); return }
        #expect(due > today)
    }

    @Test func stabilityIsWhereNineInTenAreRemembered() {
        let memory = Memory(first: .good)
        #expect(abs(memory.retrievability(after: memory.stability) - 0.9) < 1e-9)
        #expect(abs(memory.interval(for: 0.9) - memory.stability) < 1e-9)
    }

    /// The expected numbers come from a second program written from the same formulas and weights. That catches a slip
    /// in the arithmetic. The formulas and weights were read against py-fsrs 4.1.1, which has not been run.
    @Test func memoryMatchesAWorkedExample() {
        var memory = Memory(first: .again)
        for days in [0, 1, 3, 8, 21] { memory = memory.answered(.good, after: days) }
        #expect(abs(memory.stability - 48.265_49) < 0.0001, "\(memory.stability)")
        #expect(abs(memory.difficulty - 7.104_42) < 0.0001, "\(memory.difficulty)")
    }

    /// The same, for the days between answers that are each given exactly when the card falls due.
    @Test func intervalsMatchAWorkedExample() {
        var card = Card(front: "volver", back: "to return"), now = time(today), waits: [Int] = []
        for grade in [Grade.good, .good, .good, .good, .good, .good, .again, .again, .good, .good, .good, .good, .good] {
            let answeredOn = clock.day(at: now)
            card = plain.answer(card, grade, at: now, clock: clock)
            switch card.stage {
            case .new: Issue.record("An answered card is no longer new")
            case .learning(_, let due), .relearning(_, let due): (now, waits) = (due, waits + [0])
            case .review(let due): (now, waits) = (time(due), waits + [due - answeredOn])
            }
        }
        #expect(waits == [0, 4, 14, 44, 125, 328, 0, 0, 7, 16, 34, 71, 142])
    }

    @Test func noIntervalIsLongerThanTheCeiling() throws {
        var card = learned()
        card.memory = Memory(stability: 5_000, difficulty: 2)
        let due = try #require(card.dueDay(clock: clock))
        #expect(plain.waits(for: card, at: time(due), clock: clock)[.easy] == .days(plain.longestInterval))
    }

    @Test func rememberingLateProvesMore() {
        let memory = Memory(first: .good)
        #expect(memory.answered(.good, after: 9).stability > memory.answered(.good, after: 3).stability)
    }

    @Test func forgettingNeverMakesAMemoryStronger() {
        for days in [1, 5, 40, 400] {
            let memory = Memory(stability: 30, difficulty: 5)
            #expect(memory.answered(.again, after: days).stability <= memory.stability)
        }
    }

    /// A card failed when it was new and failed again two days later. The formula for forgetting gives 0.3403 days, which
    /// is less than the 0.4026 it had but more than the cap allows.
    @Test func forgettingAWeakMemoryIsHeldToTheCap() {
        let weak = Memory(first: .again)
        let after = weak.answered(.again, after: 2)
        #expect(abs(after.stability - 0.285_95) < 0.0001, "\(after.stability)")
        #expect(abs(after.stability - weak.stability / exp(Memory.weights[17] * Memory.weights[18])) < 1e-9)
    }

    /// A strong one loses far more than that, so the cap changes nothing.
    @Test func forgettingAStrongMemoryIsNotHeldToTheCap() {
        let strong = Memory(stability: 30, difficulty: 5), cap = strong.stability / exp(Memory.weights[17] * Memory.weights[18])
        #expect(strong.answered(.again, after: 30).stability < cap / 2)
    }

    @Test func betterAnswersWaitLonger() throws {
        let card = learned()
        let due = try #require(card.dueDay(clock: clock))
        for scheduler in [plain, Scheduler()] {
            let waits = scheduler.waits(for: card, at: time(due), clock: clock)
            guard case .days(let hard) = waits[.hard], case .days(let good) = waits[.good], case .days(let easy) = waits[.easy] else {
                Issue.record("A review should be followed by whole days"); return
            }
            #expect(hard < good && good < easy)
        }
    }

    @Test func theNumberUnderTheButtonIsTheNumberYouGet() throws {
        let card = learned(), scheduler = Scheduler()
        let due = try #require(card.dueDay(clock: clock))
        for grade in [Grade.hard, .good, .easy] {
            let next = scheduler.answer(card, grade, at: time(due), clock: clock)
            #expect(scheduler.waits(for: card, at: time(due), clock: clock)[grade] == next.dueDay(clock: clock).map { .days($0 - due) })
        }
    }

    @Test func dailyLimitCountsOnlyNewCards() {
        var library = SampleLibrary.make(today: today, clock: clock)
        let deck = SampleLibrary.deckID(4)
        #expect(library.newAllowance(for: deck, on: today) == library.settings.newPerDay)
        library.reviews.append(Review(card: UUID(), deck: deck, day: today, grade: .good, wasNew: true, seconds: 5))
        library.reviews.append(Review(card: UUID(), deck: deck, day: today, grade: .good, wasNew: false, seconds: 5))
        #expect(library.newAllowance(for: deck, on: today) == library.settings.newPerDay - 1)
        #expect(library.newAllowance(for: deck, on: today + 1) == library.settings.newPerDay)
    }

    @MainActor
    @Test func undoPutsEverythingBack() async throws {
        let library = SampleLibrary.make(today: today, clock: clock), repository = MockLibraryRepository(library)
        let model = StudyViewModel(deck: SampleLibrary.deckID(0), stone: SampleLibrary.stone(0), repository: repository,
                                   time: FixedTime(today, hour: 9, timeZone: clock.timeZone), speaker: SilentSpeaker())
        await model.load()
        let first = model.state.value?.card.id
        for grade in [Grade.again, .good, .easy] {
            model.turn()
            await model.answer(grade)
        }
        #expect(try await repository.library() != library)
        for _ in 0..<3 { await model.undo() }
        #expect(try await repository.library() == library)
        #expect(model.state.value?.card.id == first)
        #expect(!model.canUndo)
    }

    @MainActor
    @Test func aFailedSaveKeepsTheCard() async {
        let library = SampleLibrary.make(today: today, clock: clock)
        let model = StudyViewModel(deck: SampleLibrary.deckID(0), stone: SampleLibrary.stone(0),
                                   repository: MockLibraryRepository(library, behaviour: .failingWrites),
                                   time: FixedTime(today, hour: 9, timeZone: clock.timeZone), speaker: SilentSpeaker())
        await model.load()
        let card = model.state.value?.card
        model.turn()
        await model.answer(.good)
        #expect(model.problem != nil)
        #expect(model.state.value?.card == card)
    }
}
