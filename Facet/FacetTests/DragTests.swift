@testable import Facet
import Foundation
import Testing

/// Every drag that saves something. A gesture may go on calling the closures it was given before the finger moved, so
/// these are made first and used after, and what they save has to come from where the drag ended.
@MainActor
struct DragTests {
    private let slots = RowSlots(heights: [96, 96, 96, 96, 96])

    private func opened(_ repository: MockLibraryRepository) async -> DecksViewModel {
        let model = DecksViewModel(repository: repository, time: Bench.time)
        await model.load()
        return model
    }

    @Test(arguments: [(0, [30, 90, 200, 260], 3), (0, [100, 300, 700], 4), (4, [-60, -250, -500], 0), (0, [120, 200, 10], 0), (2, [150, -100], 1), (1, [5], 1)])
    func aDeckStaysWhereItWasLetGo(from: Int, path: [Int], place: Int) async throws {
        let repository = Bench.repository(), model = await opened(repository), rows = try #require(model.state.value)
        let list = ArrangeList(rows: rows, onMove: model.move, onDrop: { _, _ in }, onNudge: { _, _ in })
        let drop: (Deck.ID, Int) async -> Void = model.drop
        // From here on nothing asks the model where the row is.
        var held = HeldRow(id: rows[from].id, index: from, slots: slots)
        for distance in path {
            if let next = held.move(by: CGFloat(distance)) { list.onMove(held.id, next) }
        }
        await drop(held.id, held.place)
        var expected = rows.map(\.id)
        expected.insert(expected.remove(at: from), at: place)
        #expect(held.place == place)
        #expect(try await repository.library().decks.map(\.id) == expected)
        #expect(model.state.value?.map(\.id) == expected)
    }

    /// Going back starts at the left edge and heads right. Anything else is left for the page.
    @Test(arguments: [(CGSize(width: 300, height: 20), 8, true), (CGSize(width: 300, height: 20), 24, true), (CGSize(width: 300, height: 20), 120, false),
                      (CGSize(width: -300, height: 20), 8, false), (CGSize(width: 40, height: -300), 8, false)])
    func onlyADragFromTheEdgeGoesBack(direction: CGSize, start: CGFloat, isWanted: Bool) {
        #expect(SidewaysDrag.isWanted(direction, from: start, edge: 24) == isWanted)
        #expect(SidewaysDrag.isWanted(direction, from: start, edge: nil) == (abs(direction.width) > abs(direction.height)))
    }

    /// Even if none of the moves on the way were heard.
    @Test func theLastPositionIsEnough() async throws {
        let repository = Bench.repository(), model = await opened(repository)
        await model.drop(Bench.spanish, at: 4)
        #expect(try await repository.library().decks.last?.id == Bench.spanish)
    }

    @Test(arguments: [(CGSize(width: -150, height: 20), Grade.again), (CGSize(width: 150, height: -20), .good), (CGSize(width: 10, height: -150), .easy), (CGSize(width: 10, height: 150), .hard)])
    func aCardThrownAsideIsAnswered(move: CGSize, grade: Grade) async throws {
        let repository = Bench.repository()
        let model = StudyViewModel(deck: Bench.spanish, stone: SampleLibrary.stone(0), repository: repository, time: Bench.time, speaker: SilentSpeaker())
        let answer: (Grade) async -> Void = { await model.answer($0) }
        await model.load()
        model.turn()
        let thrown = try #require(CardThrow(move, isSideways: false).grade(reach: 0))
        await answer(thrown)
        #expect(thrown == grade)
        #expect(try await repository.library().reviews.last?.grade == grade)
    }

    @Test func aSmallDragAnswersNothingUnlessItIsAFlick() {
        let small = CGSize(width: 60, height: 0), tiny = CGSize(width: 20, height: 0)
        #expect(CardThrow(small, isSideways: false).grade(reach: 90) == nil)
        #expect(CardThrow(small, isSideways: false).grade(reach: 400) == .good)
        #expect(CardThrow(tiny, isSideways: false).grade(reach: 400) == nil)
    }

    /// At the largest sizes up and down scroll the answer.
    @Test func readingALongAnswerDoesNotAnswer() {
        let reading = CardThrow(CGSize(width: 20, height: -400), isSideways: true)
        #expect(reading.grade(reach: 900) == nil && reading.pull == .zero)
        #expect(CardThrow(CGSize(width: -200, height: 40), isSideways: true).grade(reach: 0) == .again)
    }

    @Test func aSwipeAcrossARowIsNotATap() async {
        let swipes = SwipeGuard(pause: .milliseconds(20)), box = Counter()
        let began = swipes.began, ended = swipes.ended, tap = { swipes.tap { box.count += 1 } }
        tap()
        #expect(box.count == 1)
        began()
        tap()
        ended()
        tap()
        #expect(box.count == 1, "told of the lift before or after, it is still the same touch")
        #expect(await eventually { !swipes.isSwiping })
        tap()
        #expect(box.count == 2)
    }

    @Test func aSecondSwipeIsNotLetThroughByTheEndOfTheFirst() async {
        let swipes = SwipeGuard(pause: .milliseconds(20))
        swipes.began()
        swipes.ended()
        swipes.began()
        try? await Task.sleep(for: .milliseconds(60))
        #expect(swipes.isSwiping)
    }

    private final class Counter { var count = 0 }
}
