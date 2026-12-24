@testable import Facet
import SwiftUI
import Testing
import UIKit

/// Reads the screen the way VoiceOver would, because what is hidden from it, what has no name and how big its targets
/// are cannot be seen in a picture.
@MainActor
@Suite(.serialized)
struct AccessibilityTests {
    enum Page: String, CaseIterable, Sendable {
        case home, decks, progress, deck, question, answer, choosing, typing, settings, editDeck, editCard, paste

        /// Things that must be there to be heard. For what scrolls, one of them is a good way down.
        var landmarks: [String] {
            switch self {
            case .home: ["18 to review", "Review", "Cards due in the next week"]
            case .decks: ["Decks", "New deck", "Settings", "Change the order"]
            case .progress: ["146 words", "Words remembered", "Time spent"]
            case .deck: ["Spanish verbs", "Review 18", "Search the cards"]
            case .question: ["volver", "Show the answer", "Stop reviewing"]
            case .answer: ["to return", "Vuelvo en cinco minutos."]
            case .choosing: ["to return"]
            case .typing: ["to return", "Your answer", "I don’t know"]
            case .settings: ["New cards a day", "Appearance", "Off"]
            case .editDeck: ["Name", "Cushion", "Delete this deck"]
            case .editCard: ["Word", "Note", "Delete this card"]
            case .paste: ["Your list", "Add 5 cards"]
            }
        }

        var isOverAnother: Bool { ![.home, .decks, .progress].contains(self) }
    }

    private func open(_ page: Page, _ library: Library = Bench.samples, size: DynamicTypeSize = .large) async throws -> Hosted {
        let app = AppEnvironment(repository: Bench.repository(library), time: Bench.time)
        let route = DeckRoute(deck: Bench.spanish, stone: SampleLibrary.stone(0))
        var staging = RootView.Staging()
        switch page {
        case .home: break
        case .decks: app.router.tab = .decks
        case .progress: app.router.tab = .progress
        case .deck: app.router.deck = route
        case .question: app.router.study = route
        case .answer: (app.router.study, staging.opening) = (route, .answer)
        case .choosing: (app.router.study, staging.mode) = (route, .choose)
        case .typing: (app.router.study, staging.mode) = (route, .type)
        case .settings: app.router.sheet = .settings
        case .editDeck: app.router.sheet = .editDeck(Bench.spanish)
        case .editCard: app.router.sheet = .editCard(SampleLibrary.cardID(0, 0), in: Bench.spanish)
        case .paste: (app.router.sheet, staging.pasted) = (.paste(Bench.spanish), LaunchOptions.list)
        }
        let hosted = try Hosted(RootView(app: app, staging: staging).environment(\.dynamicTypeSize, size))
        _ = await eventually { page.landmarks.allSatisfy { name in hosted.labels.contains { $0.contains(name) } } }
        // A sheet finishes rising a moment after it appears.
        try await Task.sleep(for: .milliseconds(500))
        return hosted
    }

    @Test(arguments: Page.allCases)
    func everythingHasANameAndIsBigEnoughToTouch(page: Page) async throws {
        let screen = try await open(page)
        defer { screen.close() }
        for name in page.landmarks { #expect(screen.labels.contains { $0.contains(name) }, "\(name) in \(screen.labels)") }
        #expect(screen.elements.allSatisfy { !$0.label.isEmpty }, "something has no name: \(screen.labels)")
        for button in screen.elements where button.isButton {
            #expect(button.frame.width >= 43.5 && button.frame.height >= 43.5, "\(button.label) is \(button.frame.size)")
        }
        for element in screen.elements { #expect(element.frame.height < 700, "\(element.label) fills the screen: \(element.frame)") }
        #expect(!page.isOverAnother || !screen.labels.contains("Progress"), "the navigation underneath can still be reached: \(screen.labels)")
    }

    /// A button is announced, and pressed by Voice Control, where its frame says it is. Nothing done to the page around it
    /// may spread that frame.
    @Test(arguments: [Page.decks, .deck, .question, .answer])
    func theButtonsAlongTheTopKeepToThemselves(page: Page) async throws {
        let screen = try await open(page)
        defer { screen.close() }
        let names = ["Back", "Change this deck", "Add a card", "Settings", "New deck", "Stop reviewing", "How to answer"]
        let buttons = screen.elements.filter { $0.isButton && names.contains($0.label) }
        #expect(buttons.count == (page == .deck ? 3 : 2), "\(screen.labels)")
        for button in buttons {
            #expect(button.frame.width <= 60 && button.frame.height <= 60 && button.frame.maxY <= 140, "\(button.label) is at \(button.frame)")
        }
        for (one, other) in zip(buttons, buttons.dropFirst()) {
            #expect(!one.frame.insetBy(dx: 1, dy: 1).intersects(other.frame), "\(one.label) is under \(other.label)")
        }
    }

    /// The two-finger scrub that means "go back".
    @Test(arguments: [Page.deck, .question, .settings])
    func theEscapeGestureCloses(page: Page) async throws {
        let screen = try await open(page)
        defer { screen.close() }
        #expect(!screen.labels.contains("Progress"))
        let name = page == .deck ? "Search the cards" : page == .question ? "Show the answer" : "Appearance"
        #expect(screen.escape(from: name))
        #expect(await eventually { screen.labels.contains("Progress") }, "\(screen.labels)")
    }

    /// The answer and the four grades are all there at the largest text, with the grades after the answer and not over it.
    @Test func gradesFollowTheAnswerAtTheLargestText() async throws {
        let screen = try await open(.answer, size: .accessibility5)
        defer { screen.close() }
        let example = try #require(screen.element("Vuelvo en cinco minutos.") ?? screen.elements.last { $0.label.contains("cinco minutos") }, "\(screen.labels)")
        for grade in ["Again", "Hard", "Good", "Easy"] {
            let button = try #require(screen.elements.first { $0.label.hasPrefix(grade) }, "\(grade) in \(screen.labels)")
            #expect(button.frame.minY >= example.frame.maxY, "\(grade) covers the answer")
            #expect(button.frame.minX >= 0 && button.frame.maxX <= 393)
        }
    }

    @Test func chartsAreReadAndStepped() async throws {
        let screen = try await open(.progress)
        defer { screen.close() }
        let curve = try #require(screen.element("Words remembered"))
        #expect(curve.value == "Remembered today, 146 words" && curve.traits.contains(.adjustable))
        curve.object.accessibilityDecrement()
        #expect(await eventually { screen.element("Words remembered")?.value.hasPrefix("Remembered on 23 December") == true })
    }

    @Test func theAnswerIsReachedAndGivenWithoutSight() async throws {
        let screen = try await open(.question)
        defer { screen.close() }
        #expect(!screen.labels.contains("to return"), "the answer is given away: \(screen.labels)")
        try await screen.press("Show the answer")
        #expect(await eventually { screen.labels.contains { $0.contains("to return") } })
        let good = try #require(screen.elements.first { $0.label.hasPrefix("Good") })
        #expect(good.label == "Good, again in 16 days")
        #expect(good.object.accessibilityActivate())
        #expect(await eventually { screen.labels.contains("17 left") }, "\(screen.labels)")
    }

    @Test func aDeletedCardIsOfferedBack() async throws {
        let screen = try await open(.editCard)
        defer { screen.close() }
        try await screen.press("Delete this card")
        #expect(await eventually { screen.labels.contains("hablar deleted") }, "\(screen.labels)")
        try await screen.press("Undo")
        #expect(await eventually { !screen.labels.contains("hablar deleted") })
    }

    /// A deck is deleted from a sheet that is over its page, and both have to go before the offer can be seen.
    @Test func aDeletedDeckIsOfferedBack() async throws {
        let app = AppEnvironment(repository: Bench.repository(), time: Bench.time)
        (app.router.tab, app.router.deck) = (.decks, DeckRoute(deck: Bench.spanish, stone: SampleLibrary.stone(0)))
        app.router.sheet = .editDeck(Bench.spanish)
        let screen = try Hosted(RootView(app: app))
        defer { screen.close() }
        #expect(await eventually { screen.button("Delete this deck") != nil })
        try await screen.press("Delete this deck")
        #expect(await eventually { screen.button("Undo") != nil && screen.labels.contains("Spanish verbs deleted") }, "\(screen.labels)")
        #expect(app.router.sheet == nil && app.router.deck == nil)
        let undo = try #require(screen.button("Undo"))
        #expect(undo.frame.minY > 0 && undo.frame.maxY < 852)
        try await screen.press("Undo")
        #expect(await eventually { screen.labels.contains { $0.contains("Spanish verbs") } && screen.button("Undo") == nil }, "\(screen.labels)")
        #expect(try await app.repository.library() == Bench.samples)
    }

    @Test func aDamagedLibraryHasAWayOutThatAsksOnce() async throws {
        let app = AppEnvironment(repository: Bench.repository(Bench.samples, .damaged), time: Bench.time)
        let screen = try Hosted(RootView(app: app))
        defer { screen.close() }
        #expect(await eventually { screen.button("Try again") != nil && screen.button("Start with no decks") != nil }, "\(screen.labels)")
        try await screen.press("Start with no decks")
        #expect(await eventually { screen.button("Not now") != nil }, "\(screen.labels)")
        await #expect(throws: RepositoryError.unreadable) { try await app.repository.library() }
        try await screen.press("Start with no decks")
        #expect(await eventually { screen.button("Add the sample decks") != nil && screen.button("Not now") == nil }, "\(screen.labels)")
        #expect(try await app.repository.library() == Library())
    }

    @Test func aPassingErrorOffersOnlyToTryAgain() async throws {
        let screen = try Hosted(RootView(app: AppEnvironment(repository: Bench.repository(Bench.samples, .failingReads(9)), time: Bench.time)))
        defer { screen.close() }
        #expect(await eventually { screen.button("Try again") != nil })
        #expect(screen.button("Start with no decks") == nil)
    }

    @Test func anEmptyLibraryHasOneWayForward() async throws {
        let screen = try await open(.home, Library())
        defer { screen.close() }
        #expect(await eventually { screen.button("Add the sample decks") != nil }, "\(screen.labels)")
        try await screen.press("Add the sample decks")
        #expect(await eventually { screen.button("Review") != nil && screen.labels.contains("18 to review") }, "\(screen.labels)")
    }
}
