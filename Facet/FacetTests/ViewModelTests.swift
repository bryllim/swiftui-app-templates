@testable import Facet
import Foundation
import Testing

@MainActor
struct HomeTests {
    @Test func opensOnTheDeckMostWorthReviewingAndStaysPut() async throws {
        let repository = Bench.repository(), model = HomeViewModel(repository: repository, time: Bench.time)
        await model.load()
        let first = try #require(model.focused)
        #expect(first.dueCount == model.state.value?.map(\.dueCount).max())
        #expect(first.headline == "\(first.dueCount) to review" && first.action == "Review")
        let other = try #require(model.neighbour(1))
        model.focus = other.id
        let order = model.state.value?.map(\.id)
        try await repository.update { library in
            for index in library.decks[0].cards.indices { library.decks[0].cards[index].stage = .review(due: Bench.today + 5) }
        }
        await model.load()
        #expect(model.focus == other.id)
        #expect(model.state.value?.map(\.id) == order, "a deck must not move from under a finger")
    }

    @Test func aFinishedDeckHasNothingToPress() async {
        let model = HomeViewModel(repository: Bench.repository(), time: Bench.time)
        await model.load()
        let deck = model.state.value?.first { $0.id == SampleLibrary.deckID(3) }
        #expect(deck?.condition == .finished && deck?.action == nil && deck?.share == 1)
    }

    @Test func samplesFillAnEmptyLibraryOnce() async throws {
        let repository = Bench.repository(Library()), model = HomeViewModel(repository: repository, time: Bench.time)
        await model.load()
        #expect(model.state.kind == .empty)
        await model.addSamples()
        await model.addSamples()
        #expect(try await repository.library().decks.count == 5)
        await model.load()
        #expect(model.state.kind == .loaded)
    }

    @Test func overnightTheAnswerChanges() async {
        let today = HomeViewModel(repository: Bench.repository(), time: Bench.time)
        let later = HomeViewModel(repository: Bench.repository(), time: Bench.at(Bench.today + 5))
        await today.load()
        await later.load()
        #expect((later.focused?.dueCount ?? 0) > (today.focused?.dueCount ?? 0))
    }
}

@MainActor
struct DecksTests {
    @Test func theOrderIsSavedWhenARowIsDropped() async throws {
        let repository = Bench.repository(), model = DecksViewModel(repository: repository, time: Bench.time)
        await model.load()
        model.move(Bench.spanish, to: 3)
        #expect(try await repository.library() == Bench.samples, "nothing is saved while it is being dragged")
        await model.drop(Bench.spanish, at: 3)
        #expect(try await repository.library().decks.firstIndex { $0.id == Bench.spanish } == 3)
        await model.nudge(Bench.spanish, by: -1)
        #expect(try await repository.library().decks.firstIndex { $0.id == Bench.spanish } == 2)
    }

    @Test func anOrderThatCannotBeSavedGoesBack() async {
        let model = DecksViewModel(repository: Bench.repository(Bench.samples, .failingWrites), time: Bench.time)
        await model.load()
        let before = model.state.value
        model.move(Bench.spanish, to: 2)
        await model.drop(Bench.spanish, at: 2)
        #expect(model.state.value == before && model.problem != nil)
    }
}

@MainActor
struct DeckTests {
    private func opened(_ repository: MockLibraryRepository) async -> DeckViewModel {
        let model = DeckViewModel(deck: Bench.spanish, stone: SampleLibrary.stone(0), repository: repository, time: Bench.time)
        await model.load()
        return model
    }

    @Test func filtersAddUpAndNarrowTheList() async throws {
        let model = await opened(Bench.repository()), page = try #require(model.state.value)
        #expect(page.counts[.all] == 38 && model.rows.count == 38)
        #expect([CardFilter.new, .learning, .known].compactMap { page.counts[$0] }.reduce(0, +) == 38)
        for filter in CardFilter.allCases {
            model.filter = filter
            #expect(model.rows.count == page.counts[filter])
        }
    }

    @Test func searchLooksInsideTheFilter() async {
        let model = await opened(Bench.repository())
        model.search = "HABL"
        #expect(model.rows.contains { $0.front == "hablar" })
        model.search = "zebra"
        #expect(model.rows.isEmpty && model.nothingFound.contains("zebra"))
        model.showAll()
        #expect(model.rows.count == 38 && model.search.isEmpty && model.filter == .all)
    }

    @Test func aDeckThatIsGoneSaysSo() async {
        let model = DeckViewModel(deck: UUID(), stone: SampleLibrary.stone(0), repository: Bench.repository(), time: Bench.time)
        await model.load()
        #expect(model.state == .failed(LoadFailure(RepositoryError.deckMissing)))
        #expect(!LoadFailure(RepositoryError.deckMissing).canRetry && LoadFailure(RepositoryError.unreadable).canRetry)
    }
}

@MainActor
struct FormTests {
    @Test func aNewCardIsAddedAndTheFormIsReadyForTheNext() async throws {
        let repository = Bench.repository(), model = CardFormViewModel(deck: Bench.spanish, card: nil, repository: repository, time: Bench.time)
        await model.load()
        #expect(!model.canSave)
        model.fields.front = " Hablar "
        #expect(model.warning != nil && !model.canSave)
        model.fields = .init(front: " nadar ", back: "to swim", example: "  ")
        #expect(model.canSave && model.warning == nil)
        #expect(await model.save())
        let card = try #require(try await repository.library().deck(Bench.spanish)?.cards.last)
        #expect(card.front == "nadar" && card.example == nil && card.isNew)
        #expect(model.added == 1 && model.fields == .init())
        model.fields.front = "nadar"
        #expect(model.warning != nil)
    }

    @Test func changingACardKeepsWhatIsKnownAboutIt() async throws {
        let repository = Bench.repository(), id = SampleLibrary.cardID(0, 0)
        let model = CardFormViewModel(deck: Bench.spanish, card: id, repository: repository, time: Bench.time)
        await model.load()
        #expect(!model.canSave, "nothing has been changed yet")
        model.fields.back = "to talk"
        #expect(await model.save())
        let before = try #require(Bench.samples.deck(Bench.spanish)?.cards.first { $0.id == id })
        let after = try #require(try await repository.library().deck(Bench.spanish)?.cards.first { $0.id == id })
        #expect(after.back == "to talk" && after.memory == before.memory && after.stage == before.stage && after.answers == before.answers)
    }

    @Test func aFormThatCannotSaveKeepsWhatWasWritten() async {
        let model = CardFormViewModel(deck: Bench.spanish, card: nil, repository: Bench.repository(Bench.samples, .failingWrites), time: Bench.time)
        await model.load()
        model.fields = .init(front: "nadar", back: "to swim")
        #expect(await !model.save())
        #expect(model.problem != nil && model.fields.front == "nadar")
    }

    @Test func aNewDeckTakesTheCutUsedLeast() async throws {
        let repository = Bench.repository(), model = DeckFormViewModel(deck: nil, repository: repository, seed: 7)
        await model.load()
        #expect(!Bench.samples.decks.map(\.stone.cut).contains(model.stone.cut))
        #expect(!model.canSave)
        (model.name, model.language) = ("  French ", "fr-FR")
        let made = try #require(await model.save())
        #expect(made.name == "French" && made.stone.seed == 7)
        #expect(try await repository.library().decks.last == made)
    }

    @Test func aDeckCanBeRenamedAndCutAnotherWay() async throws {
        let repository = Bench.repository(), model = DeckFormViewModel(deck: Bench.spanish, repository: repository, seed: 7)
        await model.load()
        #expect(!model.canSave)
        model.stone.cut = .emerald
        #expect(await model.save() != nil)
        let deck = try #require(try await repository.library().deck(Bench.spanish))
        #expect(deck.stone.cut == .emerald && deck.cards == Bench.samples.deck(Bench.spanish)?.cards)
    }

    @Test func pastedCardsAreAddedToTheEnd() async throws {
        let repository = Bench.repository(), model = ImportViewModel(deck: Bench.spanish, repository: repository)
        await model.load()
        #expect(model.action == nil)
        model.text = "Verbs\nnadar\tto swim\nhablar\tto speak\nllover\tto rain"
        #expect(model.action == "Add 2 cards")
        #expect(model.leftOut == "1 line has no meaning beside the word, and 1 word is already here. They will be left out.")
        #expect(await model.add())
        #expect(try await repository.library().deck(Bench.spanish)?.cards.suffix(2).map(\.front) == ["nadar", "llover"])
    }
}

@MainActor
struct SettingsTests {
    @Test func aSettingIsShownAtOnceAndKept() async throws {
        let repository = Bench.repository(), model = SettingsViewModel(repository: repository), root = RootViewModel(repository: repository)
        await model.load()
        await model.set(\.newPerDay, to: 20)
        await model.set(\.hapticsEnabled, to: false)
        await model.set(\.appearance, to: .light)
        #expect(model.state.value?.newPerDay == 20)
        #expect(try await repository.library().settings == model.state.value)
        await root.load()
        #expect(root.appearance == .light && !root.hapticsEnabled)
        root.stage(.dark)
        await root.load()
        #expect(root.appearance == .dark, "a launch argument outranks the setting")
    }

    @Test func aSettingThatCannotBeKeptGoesBack() async {
        let model = SettingsViewModel(repository: Bench.repository(Bench.samples, .failingWrites))
        await model.load()
        await model.set(\.newPerDay, to: 20)
        #expect(model.state.value?.newPerDay == FacetSettings().newPerDay && model.problem != nil)
    }
}

@MainActor
struct UndoTests {
    @Test func deletingIsTakenBackExactly() async throws {
        let repository = Bench.repository(), bin = UndoViewModel(repository: repository)
        #expect(await bin.deleteDeck(Bench.spanish))
        #expect(bin.offer?.title == "Spanish verbs deleted")
        #expect(try await repository.library().deck(Bench.spanish) == nil)
        await bin.undo()
        #expect(try await repository.library() == Bench.samples && bin.offer == nil)
        #expect(await bin.deleteCard(SampleLibrary.cardID(0, 3), from: Bench.spanish))
        await bin.undo()
        #expect(try await repository.library() == Bench.samples)
    }

    @Test func theOfferEnds() async {
        let bin = UndoViewModel(repository: Bench.repository(), patience: .milliseconds(40))
        #expect(await bin.deleteDeck(Bench.spanish))
        #expect(await eventually { bin.offer == nil })
    }

    @Test func aFailedDeletionIsExplainedAndNothingIsOffered() async {
        let bin = UndoViewModel(repository: Bench.repository(Bench.samples, .failingWrites))
        #expect(await !bin.deleteDeck(Bench.spanish))
        #expect(bin.problem == LoadFailure(RepositoryError.unwritable) && bin.offer == nil)
        bin.forget()
        #expect(bin.problem == nil)
    }
}

@MainActor
struct ProgressTests {
    @Test func readsTheChartsAloud() async throws {
        let model = ProgressViewModel(repository: Bench.repository(), time: Bench.time)
        await model.load()
        let summary = try #require(model.state.value)
        #expect(summary.known == 97 && summary.total == 186)
        #expect(summary.minutes.count == 14 && summary.ahead.count == 14)
        #expect(summary.curve(at: summary.curveToday).day == "Remembered today")
        #expect(summary.curve(at: summary.curveToday + 18).day == "Left on 11 January, if you stopped now")
        #expect(summary.ahead(at: 0) == "31 cards today" && summary.ahead(at: 1).hasSuffix("tomorrow"))
        #expect(summary.minutes(at: 12).hasSuffix("yesterday"))
    }
}
