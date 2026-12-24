import SwiftUI
import Testing
import UIKit
@testable import Lacquer

/// Every drag that saves something. The closures here are made before the finger moves, as a gesture's may be, and what is
/// checked is what was written down.
@MainActor
struct GestureTests {
    private let layout = StageLayout(size: CGSize(width: 393, height: 852), top: 59, bottom: 34)

    // MARK: The deck

    private func hand(_ stage: Stage) -> (hand: DeckHand, arm: CGPoint) {
        let motion = DeckMotion(), deck = layout.deck, angle = deck.arm.angle(at: stage.player.needleRadius)
        motion.step(to: Stage.evening, aim: .init(spin: 200, arm: angle, isUp: false, light: 1))
        return (DeckHand(player: stage.player, motion: motion), deck.needle(angle))
    }

    @Test func theArmLandsWhereItIsLetGoAndThatIsSaved() async throws {
        let stage = Stage(), deck = layout.deck
        await stage.play(Catalogue.lamplit, from: 1)
        let (hand, start) = hand(stage), goal = deck.needle(deck.arm.angle(at: 0.62)), wanted = try #require(stage.player.plan.place(at: 0.62))
        let changed = { (point: CGPoint) in _ = hand.move(.init(start: start, location: point, predicted: point), on: deck) }
        let ended = { (point: CGPoint) in hand.release(.init(start: start, location: point, predicted: point), on: deck, width: 393) }
        for step in 1...9 { changed(CGPoint(x: start.x + (goal.x - start.x) * Double(step) / 10, y: start.y + (goal.y - start.y) * Double(step) / 10)) }
        #expect(stage.player.aim != nil && !stage.deck.isRunning, "the needle is up while it is carried")
        // The last tenth is only heard of when the finger is lifted.
        #expect(ended(goal) == .needle)
        #expect(stage.player.aim == nil && stage.player.track?.id == wanted.track)
        #expect(await eventually { stage.deck.isRunning })
        #expect(abs(stage.player.seconds - wanted.seconds) < 0.5)
        let saved = try await stage.saved()
        #expect(saved.queue.current?.track == wanted.track && abs(saved.position - wanted.seconds) < 0.5)
    }

    @Test func aHardPushIsTheNextTrackAndASoftOneIsNothing() async throws {
        let stage = Stage(), deck = layout.deck
        await stage.play(Catalogue.lamplit, from: 1)
        let (hand, _) = hand(stage), start = CGPoint(x: deck.centre.x + 40, y: deck.centre.y)
        func push(_ distance: CGFloat, predicted: CGFloat) -> DeckHand.Landing? {
            let changed = { (x: CGFloat) in hand.move(.init(start: start, location: CGPoint(x: start.x + x, y: start.y), predicted: start), on: deck) }
            #expect(changed(distance / 2) == .pushed(distance / 2))
            return hand.release(.init(start: start, location: CGPoint(x: start.x + distance, y: start.y), predicted: CGPoint(x: start.x + predicted, y: start.y)), on: deck, width: 393)
        }
        #expect(push(-90, predicted: -240) == .next)
        #expect(push(90, predicted: 240) == .previous)
        #expect(push(-90, predicted: -100) == .back)
        #expect(stage.player.track?.id == Catalogue.lamplit.tracks[1].id, "the record has to leave first")
        stage.player.next()
        #expect(try await stage.saved().queue.current?.track == Catalogue.lamplit.tracks[2].id)
    }

    @Test func aTouchTakenAwaySkipsNothing() async {
        let stage = Stage(), deck = layout.deck
        await stage.play(Catalogue.lamplit)
        let (hand, _) = hand(stage), start = CGPoint(x: deck.centre.x + 40, y: deck.centre.y)
        hand.move(.init(start: start, location: CGPoint(x: start.x - 200, y: start.y), predicted: CGPoint(x: -500, y: start.y)), on: deck)
        #expect(hand.cancel() == .back)
        #expect(hand.cancel() == nil, "only once")
    }

    @Test func besideTheRecordNothingHappens() async {
        let stage = Stage(), deck = layout.deck
        await stage.play(Catalogue.lamplit)
        let (hand, _) = hand(stage), start = CGPoint(x: deck.centre.x + deck.radius + 30, y: deck.centre.y + deck.radius * 0.7)
        #expect(hand.move(.init(start: start, location: CGPoint(x: 0, y: start.y), predicted: start), on: deck) == nil)
        #expect(hand.release(.init(start: start, location: start, predicted: start), on: deck, width: 393) == nil && !stage.player.isHeld)
    }

    @Test func theGrooveLineSeeks() async throws {
        let stage = Stage()
        await stage.play(Catalogue.lamplit)
        let aim = { stage.player.aim(atSeconds: $0) }, drop = { stage.player.drop() }
        for seconds in stride(from: 5.0, through: 60, by: 5) { aim(seconds) }
        #expect(stage.player.place?.seconds == 60)
        drop()
        #expect(stage.player.seconds == 60 && stage.player.isPlaying && stage.deck.isRunning)
        #expect(abs(try await stage.saved().position - 60) < 0.01)
    }

    // MARK: Rows

    /// Drags the first row to the end with closures that know only the order from before.
    private func drag<ID: Hashable & Sendable>(_ ids: [ID], from: Int, by distance: CGFloat) -> (id: ID, next: ID?)? {
        let carry = RowCarry<ID>()
        for id in ids { carry.heights[id] = 60 }
        let changed = { (y: CGFloat) in _ = carry.drag(ids[from], by: y, among: ids) }, ended = { (y: CGFloat) in carry.drop(at: y) }
        for step in 1...9 { changed(distance * CGFloat(step) / 10) }
        let landed = ended(distance)
        #expect(carry.held == nil && carry.offset(of: ids[from]) == 0)
        return landed
    }

    @Test func draggingAQueueRowSaves() async throws {
        let stage = Stage()
        await stage.play(Catalogue.lamplit)
        let before = stage.player.queue.upcoming.map(\.id), landed = try #require(drag(before, from: 0, by: 130))
        #expect(landed.id == before[0] && landed.next == before[3])
        // The track may end while the finger is down, which moves every place in the queue by one.
        stage.player.next()
        stage.player.move(landed.id, before: landed.next)
        let saved = try await stage.saved().queue
        #expect(saved.items.map(\.id).firstIndex(of: before[0]) == (saved.items.map(\.id).firstIndex(of: before[3]) ?? 0) - 1 || saved.current?.id == before[0])
    }

    @Test func draggingAMixRowSavesEvenWithTheSameTrackTwice() async throws {
        let mix = Mix(id: UUID(), title: "Twice", tracks: ["lamplit/1", "low-water/1", "lamplit/1", "two-rivers/2"], made: Stage.evening)
        let stage = Stage(Library(mixes: [mix]))
        await stage.app.mixes.load()
        let landed = try #require(drag(mix.rows.map(\.id), from: 0, by: 185))
        #expect(landed.next == nil)
        stage.app.mixes.move(landed.id, before: landed.next, in: mix.id)
        #expect(try await stage.saved().mixes[0].tracks == ["low-water/1", "lamplit/1", "two-rivers/2", "lamplit/1"])
    }

    @Test func aRowPutBackWhereItWasChangesNothing() { #expect(drag([1, 2, 3], from: 1, by: 12) == nil) }

    @Test func aDraggedRowStaysUnderTheFinger() {
        let carry = RowCarry<Int>(), ids = [1, 2, 3, 4]
        for (id, height) in zip(ids, [60, 104, 60, 82] as [CGFloat]) { carry.heights[id] = height }
        for y in stride(from: 0.0, through: 260, by: 4) {
            carry.drag(1, by: y, among: ids)
            struct Row: Identifiable { var id: Int }
            let order = carry.arranged(ids.map(Row.init)).map(\.id), top = order.prefix { $0 != 1 }.reduce(0) { $0 + (carry.heights[$1] ?? 0) }
            #expect(abs(top + carry.offset(of: 1) - y) < 0.001)
        }
        carry.cancel()
        #expect(carry.held == nil)
    }

    @Test func aRowGoesOnlyIfItIsMovedAndThrown() {
        let carry = RowCarry<Int>()
        #expect(carry.isThrown(-120, towards: -260))
        #expect(!carry.isThrown(-40, towards: -400), "a twitch")
        #expect(!carry.isThrown(-120, towards: -20), "thought better of it")
        #expect(!carry.isThrown(200, towards: 400))
    }

    // MARK: Taps

    @Test func aFingerThatWentSidewaysHasNotTapped() async {
        let trail = TouchTrail()
        var taps = 0
        trail.began(at: CGPoint(x: 200, y: 300))
        trail.moved(to: CGPoint(x: 205, y: 304))
        trail.ended()
        trail.tap { taps += 1 }
        #expect(taps == 1, "nobody's finger is perfectly still")
        trail.began(at: CGPoint(x: 200, y: 300))
        trail.moved(to: CGPoint(x: 240, y: 302))
        // Coming back does not make it a tap again.
        trail.moved(to: CGPoint(x: 201, y: 302))
        trail.tap { taps += 1 }
        trail.ended()
        trail.tap { taps += 1 }
        #expect(taps == 1)
        #expect(await eventually { !trail.isSwipe }, "and then it is forgotten, so VoiceOver can press things")
    }

    private final class Finger: UITouch {
        var place = CGPoint.zero
        override func location(in view: UIView?) -> CGPoint { place }
    }

    /// What the window hears is what buttons go by.
    @Test func theWindowTellsASwipeFromATap() async {
        let listener = TouchListener(), finger = Finger(), other = Finger()
        finger.place = CGPoint(x: 300, y: 400)
        listener.touchesBegan([finger], with: UIEvent())
        finger.place.x = 260
        // A second finger doesn't take over from the first.
        listener.touchesBegan([other], with: UIEvent())
        listener.touchesMoved([finger], with: UIEvent())
        var taps = 0
        TouchTrail.shared.tap { taps += 1 }
        #expect(taps == 0)
        listener.touchesEnded([finger], with: UIEvent())
        #expect(await eventually { !TouchTrail.shared.isSwipe })
        TouchTrail.shared.tap { taps += 1 }
        #expect(taps == 1)
        #expect(!listener.cancelsTouchesInView && !listener.delaysTouchesEnded, "it takes no touch from anything else")
    }

    @Test func voiceOverHasNoFingerAndAlwaysPresses() async throws {
        var presses = 0
        let hosted = try Hosted(ActionRow(title: "Row") { presses += 1 })
        defer { hosted.close() }
        try await hosted.press("Row")
        #expect(presses == 1)
    }
}
