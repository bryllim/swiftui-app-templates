import Foundation
import Testing
@testable import Lacquer

/// The arithmetic of turning a record with a finger, and the finger itself.
@MainActor
struct HandTurnTests {
    /// Turns from one bearing to another at a steady rate, and says how it went.
    private func turn(from: Double, by degrees: Double, over seconds: Double, step: Double = 1.0 / 120) -> (hand: HandTurn, turned: Double) {
        var hand = HandTurn(bearing: HandTurn.shortest(from), velocity: 0, at: 0), turned = 0.0, time = 0.0
        while time < seconds - 1e-9 {
            time = min(time + step, seconds)
            turned += hand.move(to: HandTurn.shortest(from + degrees * time / seconds), at: time)
        }
        return (hand, turned)
    }

    @Test(arguments: [90.0, -90, 200, -350, 720, -1080]) func itAddsUpToWhatTheFingerDid(degrees: Double) {
        let result = turn(from: 130, by: degrees, over: abs(degrees) / 300)
        #expect(abs(result.turned - degrees) < 1e-6)
        #expect(abs(result.hand.velocity - (degrees > 0 ? 300 : -300)) < 0.5)
    }

    @Test func theSeamBetween180AndMinus180IsNotATurn() {
        #expect(HandTurn.shortest(350) == -10 && HandTurn.shortest(-350) == 10 && HandTurn.shortest(20) == 20)
        var hand = HandTurn(bearing: 179, velocity: 0, at: 0)
        let over = hand.move(to: -179, at: 0.01)
        #expect(abs(over - 2) < 1e-9)
        let back = hand.move(to: 179, at: 0.02)
        #expect(abs(back + 2) < 1e-9)
    }

    @Test func clockwiseOnScreenIsForwards() {
        let spindle = CGPoint(x: 100, y: 100)
        let right = HandTurn.bearing(of: CGPoint(x: 150, y: 100), from: spindle), below = HandTurn.bearing(of: CGPoint(x: 100, y: 150), from: spindle)
        #expect(HandTurn.shortest(below - right) == 90)
    }

    @Test func touchesThatComeInPairsDoNotLookLikeASprint() {
        var hand = HandTurn(bearing: 0, velocity: 200, at: 0)
        // Two reports half a millisecond apart, every sixtieth of a second, at the speed of the motor.
        for frame in 1...30 {
            let time = Double(frame) / 60
            _ = hand.move(to: HandTurn.shortest(200 * time - 1), at: time)
            _ = hand.move(to: HandTurn.shortest(200 * time), at: time + 0.0005)
            #expect(hand.velocity > 120 && hand.velocity < 280, "\(hand.velocity) at \(time)")
        }
    }

    @Test func aStillFingerStopsTheRecordOnce() {
        var hand = turn(from: 0, by: 90, over: 0.3).hand
        let tooSoon = hand.rest(at: 0.3 + HandTurn.patience * 0.8)
        #expect(!tooSoon, "it might only be slow")
        let stopped = hand.rest(at: 0.3 + HandTurn.patience * 1.2)
        #expect(stopped)
        #expect(hand.velocity == 0)
        let twice = hand.rest(at: 1)
        #expect(!twice, "it is only stopped once")
        _ = hand.move(to: 92, at: 1.01)
        #expect(hand.velocity > 0 && hand.velocity < 200, "and starts gently")
    }

    @Test func aThrowSettlesTheSameAtAnyFrameRate() {
        func settle(_ step: Double) -> (velocity: Double, turned: Double) {
            var velocity = 900.0, turned = 0.0
            for _ in 0..<Int((1 / step).rounded()) {
                let next = HandTurn.coast(velocity, towards: 200, for: step)
                (velocity, turned) = (next.velocity, turned + next.turned)
            }
            return (velocity, turned)
        }
        let fast = settle(1.0 / 120), slow = settle(1.0 / 20)
        #expect(abs(fast.velocity - slow.velocity) < 1e-6 && abs(fast.turned - slow.turned) < 1e-6)
        #expect(fast.velocity > 200 && fast.velocity < 240)
    }

    // MARK: On the deck

    /// A finger going round the spindle, given to closures made before it moved, with a clock that the test turns.
    @Test func turningMovesTheMusicByTheAngle() async throws {
        let stage = Stage(), deck = StageLayout(size: CGSize(width: 393, height: 852), top: 59, bottom: 34).deck
        await stage.play(Catalogue.lamplit)
        stage.pass(30)
        let motion = DeckMotion()
        motion.step(to: Stage.evening, aim: .init(spin: 200, arm: deck.arm.parked, isUp: false, light: 1))
        var time = 0.0
        let hand = DeckHand(player: stage.player, motion: motion) { time }
        func at(_ degrees: Double) -> CGPoint {
            CGPoint(x: deck.centre.x + cos(degrees * .pi / 180) * deck.radius * 0.6, y: deck.centre.y + sin(degrees * .pi / 180) * deck.radius * 0.6)
        }
        let start = at(150), moved = { (point: CGPoint) in _ = hand.move(.init(start: start, location: point, predicted: point), on: deck) }
        moved(at(152))
        #expect(stage.player.isHeld)
        for frame in 1...60 {
            time += 1.0 / 60
            moved(at(152 + Double(frame) * 100 / 60))
            stage.pass(1.0 / 60)
        }
        // One second at half speed is half a second of music.
        #expect(abs(stage.player.seconds - 30.5) < 0.06, "\(stage.player.seconds)")
        #expect(abs(motion.velocity - 100) < 2)
        let before = stage.player.seconds
        for frame in 1...60 {
            time += 1.0 / 60
            moved(at(252 - Double(frame) * 400 / 60))
            stage.pass(1.0 / 60)
        }
        #expect(abs(stage.player.seconds - before + 2) < 0.15, "backwards at twice the speed")
        #expect(hand.release(.init(start: start, location: at(212), predicted: at(212)), on: deck, width: 393) == nil)
    }

    @Test func lettingGoGivesItBackToTheMotor() async {
        let stage = Stage()
        await stage.play(Catalogue.lamplit)
        stage.player.turnByHand(degreesPerSecond: 0)
        stage.pass(5)
        #expect(stage.player.seconds == 0, "held still")
        stage.player.letGo()
        #expect(!stage.player.isHeld && stage.player.isPlaying)
        stage.pass(5)
        #expect(abs(stage.player.seconds - 5) < 1e-6)
    }

    @Test func aRecordAtRestCanBeTurnedAndStopsAgain() async {
        let stage = Stage()
        await stage.play(Catalogue.lamplit)
        stage.pass(20)
        stage.player.pause()
        stage.player.turnByHand(degreesPerSecond: 200)
        stage.pass(2)
        #expect(abs(stage.player.seconds - 22) < 1e-6)
        stage.player.letGo()
        stage.pass(10)
        #expect(abs(stage.player.seconds - 22) < 1e-6 && stage.player.phase == .waiting)
    }

    @Test func noHandIsFasterThanFourTimes() async {
        let stage = Stage()
        await stage.play(Catalogue.lamplit)
        stage.player.turnByHand(degreesPerSecond: 100_000)
        stage.pass(2)
        #expect(abs(stage.player.seconds - 8) < 1e-6)
    }
}
