@testable import Facet
import Foundation
import Testing

@MainActor
struct StudyTests {
    private func session(_ repository: MockLibraryRepository, _ deck: Deck.ID = Bench.spanish, mode: StudyMode? = nil,
                         speaker: SilentSpeaker = SilentSpeaker(length: .zero)) async -> StudyViewModel {
        let model = StudyViewModel(deck: deck, stone: SampleLibrary.stone(0), repository: repository, time: Bench.time, speaker: speaker, mode: mode)
        await model.load()
        return model
    }

    @Test func answeringEverythingEndsInASummary() async throws {
        let repository = Bench.repository(), model = await session(repository)
        #expect(model.state.value?.left == 18)
        while model.summary == nil {
            model.turn()
            await model.answer(.good)
            #expect(model.problem == nil)
        }
        let summary = try #require(model.summary), deck = try #require(try await repository.library().deck(Bench.spanish))
        #expect(summary.answered == 18 && summary.remembered == 18)
        #expect(summary.gained == deck.knownCount - 18 && summary.share == deck.share && summary.before < summary.share)
        #expect(try await repository.library().reviews.count == Bench.samples.reviews.count + 18)
    }

    @Test func theFinishCanBeUndone() async {
        let deck = Bench.deck(["ser"]), model = await session(Bench.repository(Library(decks: [deck])), deck.id)
        model.turn()
        await model.answer(.easy)
        #expect(model.summary != nil)
        await model.undo()
        #expect(model.summary == nil && model.state.value?.card.question == "ser")
    }

    @Test func aCardStillBeingLearnedComesRoundAgain() async {
        let deck = Bench.deck(["ser", "ir"]), model = await session(Bench.repository(Library(decks: [deck])), deck.id)
        model.turn()
        await model.answer(.again)
        #expect(model.state.value?.card.question == "ir" && model.state.value?.left == 2)
        model.turn()
        await model.answer(.easy)
        #expect(model.state.value?.card.question == "ser" && model.summary == nil)
    }

    @Test func onlyTodaysAllowanceOfNewCardsIsOffered() async {
        let deck = Bench.deck((1...30).map { "word \($0)" }), model = await session(Bench.repository(Library(decks: [deck])), deck.id)
        #expect(model.state.value?.left == FacetSettings().newPerDay)
    }

    @Test func nothingIsAnsweredBeforeTheAnswerIsSeen() async throws {
        let repository = Bench.repository(), model = await session(repository)
        await model.answer(.good)
        #expect(try await repository.library() == Bench.samples)
    }

    @Test func choosingOffersTheRightMeaningOnce() async throws {
        let model = await session(Bench.repository(), mode: .choose), card = try #require(model.state.value?.card)
        #expect(card.options.count == 4 && Set(card.options).count == 4 && card.options.contains(card.answer))
        let wrong = try #require(card.options.first { $0 != card.answer })
        model.choose(wrong)
        #expect(model.phase == .answer && model.verdict?.suggestion == .again)
        await model.answer(.again)
        let next = try #require(model.state.value?.card)
        #expect(model.verdict == nil)
        model.choose(next.answer)
        #expect(model.verdict?.suggestion == .good)
    }

    @Test func aDeckWithOneMeaningIsAskedPlainly() async {
        let deck = Bench.deck(["ser"], mode: .choose), model = await session(Bench.repository(Library(decks: [deck])), deck.id)
        #expect(model.mode == .choose && model.state.value?.card.mode == .recall)
    }

    @Test func typingAsksForTheWord() async throws {
        let deck = Bench.deck(["volver"], mode: .type), model = await session(Bench.repository(Library(decks: [deck])), deck.id)
        let card = try #require(model.state.value?.card)
        #expect(card.question == "to volver" && card.answer == "volver" && !model.canSpeak, "hearing it would give it away")
        model.type("volber")
        #expect(model.verdict?.suggestion == .hard && model.verdict?.letters.isEmpty == false && model.canSpeak)
    }

    @Test func kanaIsShownAndItsSoundTyped() async throws {
        let model = await session(Bench.repository(), SampleLibrary.deckID(1), mode: .type), card = try #require(model.state.value?.card)
        #expect(StudyCard.isTypeable(card.answer) && !StudyCard.isTypeable(card.question))
    }

    @Test func theWayOfAskingIsRememberedForTheDeck() async throws {
        let repository = Bench.repository(), model = await session(repository)
        await model.ask(.type)
        #expect(model.state.value?.card.mode == .type && model.state.value?.left == 18)
        #expect(try await repository.library().deck(Bench.spanish)?.mode == .type)
    }

    @Test func listeningNeedsAVoice() async {
        let speaker = SilentSpeaker(length: .zero), heard = await session(Bench.repository(), mode: .listen, speaker: speaker)
        #expect(heard.mode == .listen && heard.modes.contains(.listen))
        await heard.speak()
        #expect(speaker.said == [heard.state.value?.card.question])
        let deaf = await session(Bench.repository(), mode: .listen, speaker: SilentSpeaker(voices: []))
        #expect(deaf.mode == .recall && !deaf.modes.contains(.listen) && !deaf.canSpeak)
    }
}
