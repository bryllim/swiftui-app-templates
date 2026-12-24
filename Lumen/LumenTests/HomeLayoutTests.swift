import SwiftUI
import Testing
import UIKit
@testable import Lumen

struct HomeLayoutTests {
    /// The space the stage is given on each phone, once the header and navigation are taken off.
    private static let stages = [CGSize(width: 320, height: 420), CGSize(width: 375, height: 519),
                                 CGSize(width: 393, height: 650), CGSize(width: 440, height: 740)]

    @Test(arguments: stages)
    func theDiscSitsInTheMiddleWithRoomForWords(size: CGSize) {
        let layout = HomeLayout(size: size)
        #expect(layout.center.x == size.width / 2)
        #expect(layout.center.y - layout.dialRadius > 0)
        // Clear of the points round a counted habit's edge.
        #expect(layout.captionTop > layout.center.y + layout.dialRadius + 6)
        // A name, its line and a week of lights.
        #expect(size.height - layout.captionTop > 150)
    }

    @Test(arguments: stages)
    func neighboursShowAsCrescents(size: CGSize) {
        let layout = HomeLayout(size: size)
        let next = layout.center(ofPage: 3, at: 2)
        #expect(abs(size.width - (next.x - layout.diameter / 2) - HomeLayout.peek) < 0.01)
        #expect(layout.center(ofPage: 2, at: 2) == layout.center)
        #expect(layout.spacing > layout.diameter, "discs never touch")
    }

    @Test func touchesFindTheFaceOrTheDial() {
        let layout = HomeLayout(size: CGSize(width: 393, height: 650))
        #expect(layout.isOnDisc(layout.center) && !layout.isOnDial(layout.center))
        let bead = CGPoint(x: layout.center.x, y: layout.center.y - layout.dialRadius)
        #expect(layout.isOnDial(bead) && !layout.isOnDisc(bead))
        #expect(layout.focus(at: layout.center) == .center)
        #expect(layout.turn(at: bead) == 0)
        #expect(layout.turn(at: CGPoint(x: layout.center.x + 100, y: layout.center.y)) == 0.25)
        #expect(layout.turn(at: CGPoint(x: layout.center.x - 100, y: layout.center.y)) == 0.75)
    }

    @Test func pagingMovesOneAtATime() {
        let layout = HomeLayout(size: CGSize(width: 393, height: 650))
        #expect(layout.page(from: 2, dragged: -20, predicted: -30, count: 6) == 2)
        #expect(layout.page(from: 2, dragged: -20, predicted: -900, count: 6) == 3)
        #expect(layout.page(from: 2, dragged: 300, predicted: 300, count: 6) == 1)
        #expect(layout.page(from: 0, dragged: 300, predicted: 300, count: 6) == 0)
        #expect(layout.page(from: 5, dragged: -300, predicted: -300, count: 6) == 5)
    }

    @Test func theDialCrossesTheTopWithoutJumping() {
        var dial = DialTurn(goal: 8, amount: 7, turn: 0.95)
        dial.move(to: 0.05)
        #expect(abs(dial.value - 7.8) < 0.001 && dial.amount == 8)
        dial.move(to: 0.4)
        #expect(dial.amount == 8, "stops when full")
        dial.move(to: 0.15)
        #expect(dial.amount == 6)
    }

    /// Home measures the space it has. It must take the screen's size, not impose its own.
    @MainActor
    @Test(arguments: [CGSize(width: 320, height: 568), CGSize(width: 375, height: 667),
                      CGSize(width: 393, height: 852), CGSize(width: 440, height: 956)])
    func homeIsTheSizeOfTheScreen(size: CGSize) async {
        let model = HomeViewModel(repository: Stage.repository((0..<5).map { Stage.habit("Habit \($0)") }), time: Stage.time)
        await model.load()
        let host = UIHostingController(rootView: HomeScreen(model: model).environment(Router()))
        #expect(host.sizeThatFits(in: size) == size)
    }
}
