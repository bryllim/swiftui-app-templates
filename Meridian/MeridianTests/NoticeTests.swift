import SwiftUI
import Testing
@testable import Meridian

/// What is said about a change, and the way back from it.
@MainActor
struct NoticeTests {
    private struct Refusal: Error {}

    @Test func aNoticeOutlivesTheSheetItCameFrom() async throws {
        let desk = Stage.desk()
        func remove(_ model: some FormModel, _ delete: () async -> Bool) async {
            await model.load()
            #expect(await delete())
        }
        let expense = ExpenseFormModel(desk: desk, id: SampleTrips.expenseID), item = ItemFormModel(desk: desk, id: SampleTrips.placeID), bag = BagFormModel(desk: desk, id: SampleTrips.bagID)
        desk.chosen = SampleTrips.lisbonID
        await remove(expense, expense.delete)
        #expect(desk.board.notice?.text == "Dinner, Alfama deleted" && desk.board.notice?.canUndo == true)
        await desk.board.undo()
        #expect(try await desk.repository.logbook() == Stage.samples)
        desk.chosen = nil
        await remove(item, item.delete)
        #expect(desk.board.notice?.canUndo == true)
        await desk.board.undo()
        #expect(try await desk.repository.logbook() == Stage.samples)
        await remove(bag, bag.delete)
        #expect(desk.board.notice?.text == "Suitcase removed")
        await desk.board.undo()
        #expect(try await desk.repository.logbook() == Stage.samples, "the bag comes back with everything in it, in its place")
    }

    @Test func aQuietChangeLeavesTheWayBackOpen() async throws {
        let desk = Stage.desk(), model = PapersViewModel(desk: desk)
        await model.load()
        let papers = try #require(model.state.value?.papers)
        await model.remove(papers[0])
        await model.toggle(papers[3].id)
        #expect(desk.board.notice?.canUndo == true)
        await desk.board.undo()
        #expect(try await desk.repository.logbook().trip(SampleTrips.japanID)?.papers.map(\.id) == papers.map(\.id))
    }

    /// The way back may be the only one, so it is not thrown away with the first attempt.
    @Test func anUndoThatFailsCanBeTriedAgain() async {
        let board = NoticeBoard()
        var attempts = 0
        board.say("Lisbon deleted") {
            attempts += 1
            if attempts == 1 { throw Refusal() }
        }
        await board.undo()
        #expect(board.notice?.kind == .failed && board.notice?.canUndo == true)
        await board.undo()
        #expect(attempts == 2 && board.notice == nil)
        await board.undo()
        #expect(attempts == 2)
    }

    @Test func aFailureIsTakenBackOnceSomethingWorks() async {
        let desk = Stage.desk(), model = SettingsViewModel(desk: desk)
        desk.board.report(RepositoryError.unwritable)
        await model.set(\.units, .miles)
        #expect(desk.board.notice == nil)
    }
}

/// The same in real windows, where a notice once could be seen and not reached.
extension AccessibilityTests {
    enum Removal: String, CaseIterable, Sendable {
        case trip, paper, bag, expense, item, thing, packRow

        var screen: Screen {
            switch self {
            case .trip: .trips
            case .paper: .papers
            case .bag: .bag
            case .expense: .expense
            case .item: .itemEdit
            case .thing: .thing
            case .packRow: .pack
            }
        }

        var said: String {
            switch self {
            case .trip: "Patagonia deleted"
            case .paper: "Passport removed"
            case .bag: "Suitcase removed"
            case .expense: "Dinner, Alfama deleted"
            case .item: "Flight to Tokyo deleted"
            case .thing: "T-shirts removed"
            case .packRow: "Book removed"
            }
        }

        @MainActor func perform(in hosted: Hosted) async throws {
            switch self {
            case .trip: try await hosted.act("Delete", on: "Patagonia")
            case .paper: try await hosted.press("Remove Passport")
            case .bag:
                try await hosted.press("Remove this bag")
                try await hosted.press("Tap again to remove it and the 8 things in it")
            case .expense:
                try await hosted.press("Delete")
                try await hosted.press("Tap again to delete it")
            case .item:
                try await hosted.press("Delete")
                try await hosted.press("Tap again to delete Flight to Tokyo")
            case .thing: try await hosted.press("Remove from the list")
            case .packRow: try await hosted.act("Remove", on: "Book")
            }
        }
    }

    @Test(arguments: Removal.allCases)
    func whateverIsRemovedCanBePutBackFromWhereItWasRemoved(removal: Removal) async throws {
        let (app, hosted) = try Shown.open(removal.screen, MockTripRepository(Stage.samples))
        defer { hosted.close() }
        #expect(await eventually { shows(hosted, removal.screen.landmark) }, "\(hosted.labels)")
        try await Task.sleep(for: .milliseconds(600))
        try await removal.perform(in: hosted)
        #expect(await eventually { hosted.button("Undo") != nil && shows(hosted, removal.said) }, "\(hosted.labels)")
        #expect(try await app.desk.repository.logbook() != Stage.samples)
        // It is still there once the sheet has gone, and nowhere off the screen.
        try await Task.sleep(for: .milliseconds(900))
        let undo = try #require(hosted.button("Undo"), "\(hosted.labels)")
        #expect(hosted.bounds.contains(undo.frame) && undo.frame.height >= 43.5, "\(undo.frame)")
        try await hosted.press("Undo")
        try await Task.sleep(for: .milliseconds(200))
        let after = try await app.desk.repository.logbook()
        #expect(after.trips.count == 3 && after.trips.allSatisfy { $0 == Stage.samples.trip($0.id) })
    }

    @Test(arguments: [Screen.papers, .settings, .itemEdit])
    func aSheetSaysWhatItCouldNotSave(screen: Screen) async throws {
        let (_, hosted) = try Shown.open(screen, MockTripRepository(Stage.samples, behaviour: .failingWrites))
        defer { hosted.close() }
        #expect(await eventually { shows(hosted, screen.landmark) })
        try await hosted.press(screen == .papers ? "Rail pass voucher" : (screen == .settings ? "Miles" : "Save"))
        #expect(await eventually { shows(hosted, "would not let Meridian write") }, "\(hosted.labels)")
        #expect(shows(hosted, screen.landmark), "the sheet went")
        guard screen == .itemEdit else { return }
        try await Task.sleep(for: .milliseconds(900))
        let notice = try #require(hosted.elements.first { $0.label.contains("would not let Meridian write") }), save = try #require(hosted.button("Save"))
        #expect(notice.frame.maxY <= save.frame.minY, "it covers the button to try again with")
    }

    // MARK: A file that cannot be read

    @Test(arguments: AppTab.allCases)
    func aLogbookThatCannotBeReadIsNotADeadEnd(tab: AppTab) async throws {
        let screen: Screen = switch tab { case .now: .now; case .plan: .plan; case .pack: .pack }
        let (app, hosted) = try Shown.open(screen, MockTripRepository(Stage.samples, behaviour: .unreadable))
        defer { hosted.close() }
        try await hosted.press("Try again")
        try await hosted.press("Start with no trips")
        #expect(await eventually { shows(hosted, "Nothing in it is deleted") }, "\(hosted.labels)")
        #expect(app.now.state.value == nil && app.root.sheets == [.startOver], "it asks first")
        try await Task.sleep(for: .milliseconds(500))
        try await hosted.press("Start with no trips")
        #expect(await eventually { app.root.sheets.isEmpty && hosted.button("Plan a trip") != nil }, "\(hosted.labels)")
        #expect(try await app.desk.repository.logbook() == Logbook())
    }

    @Test func startingOverIsOnlyOfferedWhenNothingElseHelps() async throws {
        let (_, hosted) = try Shown.open(.now, MockTripRepository(Stage.samples, behaviour: .failingUntil(.distantFuture)))
        defer { hosted.close() }
        #expect(await eventually { hosted.button("Try again") != nil })
        #expect(hosted.button("Start with no trips") == nil)
    }

    @Test func startingOverThatFailsSaysSoAndStays() async throws {
        let (app, hosted) = try Shown.open(.now, MockTripRepository(Stage.samples, behaviour: .stuck))
        defer { hosted.close() }
        app.root.show(.startOver)
        #expect(await eventually { shows(hosted, "Nothing in it is deleted") })
        try await Task.sleep(for: .milliseconds(500))
        try await hosted.press("Start with no trips")
        #expect(await eventually { shows(hosted, "would not let Meridian write") }, "\(hosted.labels)")
        #expect(app.root.sheets == [.startOver])
    }
}
