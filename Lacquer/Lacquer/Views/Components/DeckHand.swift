import Foundation

/// What a finger on the deck is doing: swinging the arm, turning the record, or pushing the record aside.
///
/// Kept as an object, so that closures a gesture was given before the finger moved still act on where it has got to.
@MainActor
final class DeckHand {
    struct Touch: Sendable {
        var start: CGPoint
        var location: CGPoint
        /// Where it would end up if the finger let go now.
        var predicted: CGPoint

        var moved: CGVector { CGVector(dx: location.x - start.x, dy: location.y - start.y) }
    }

    enum Change: Equatable {
        case crossedGap
        /// The record has been pushed this far to the right.
        case pushed(CGFloat)
    }

    enum Landing: Equatable { case needle, next, previous, back }

    /// Decided once, a few points into a drag.
    private enum Grip {
        case arm(offset: Double)
        case turning(HandTurn)
        case pushing
        /// It began beside the record, where the arm can be but is not.
        case nothing
    }

    private let player: PlayerViewModel
    private let motion: DeckMotion
    /// The one clock for turning. A gesture's own times don't always count from the same moment as anything else.
    private let clock: () -> TimeInterval
    private var grip: Grip?
    private var coasting: Task<Void, Never>?
    /// Notices a finger that has stopped moving but not let go.
    private var watching: Task<Void, Never>?

    init(player: PlayerViewModel, motion: DeckMotion, clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        (self.player, self.motion, self.clock) = (player, motion, clock)
    }

    @discardableResult
    func move(_ touch: Touch, on deck: DeckGeometry) -> Change? {
        switch grip ?? take(touch, on: deck) {
        case .arm(let offset):
            let before = player.aim?.track
            player.aim(atRadius: deck.arm.radius(at: deck.armAngle(towards: touch.location) + offset))
            return before != nil && before != player.aim?.track ? .crossedGap : nil
        case .turning(var hand):
            let turned = hand.move(to: HandTurn.bearing(of: touch.location, from: deck.centre), at: clock())
            motion.turn(by: turned, velocity: hand.velocity)
            player.turnByHand(degreesPerSecond: hand.velocity)
            grip = .turning(hand)
            return nil
        case .pushing: return .pushed(touch.moved.dx)
        case .nothing: return nil
        }
    }

    private func take(_ touch: Touch, on deck: DeckGeometry) -> Grip {
        coasting?.cancel()
        let start = touch.start, arm = motion.arm ?? deck.arm.parked, out = CGVector(dx: start.x - deck.centre.x, dy: start.y - deck.centre.y), far = max(hypot(out.dx, out.dy), 1)
        let taken: Grip
        if DeckTouchArea.isArm(start, deck: deck, angle: arm) {
            taken = .arm(offset: arm - deck.armAngle(towards: start))
        } else if far > deck.radius {
            taken = .nothing
        } else {
            // Round the spindle turns the record. Straight towards it or away from it pushes the record across the plinth.
            let moved = touch.moved, along = abs(moved.dx * out.dx + moved.dy * out.dy) / far, round = abs(moved.dx * out.dy - moved.dy * out.dx) / far
            taken = abs(moved.dx) > abs(moved.dy) && along > round * 1.3 ? .pushing
                : .turning(HandTurn(bearing: HandTurn.bearing(of: touch.location, from: deck.centre), velocity: motion.velocity, at: clock()))
        }
        grip = taken
        if case .turning = taken { watch() }
        return taken
    }

    /// The finger is up. `width` is how wide the screen is, which decides how hard a push has to be.
    func release(_ touch: Touch, on deck: DeckGeometry, width: CGFloat) -> Landing? {
        defer { grip = nil }
        watching?.cancel()
        switch grip {
        case .arm:
            // The last stretch may not have been reported before the finger was lifted.
            move(touch, on: deck)
            player.drop()
            return .needle
        case .turning:
            coast()
            return nil
        case .pushing:
            let goal = touch.predicted.x - touch.start.x
            return abs(goal) > width * 0.42 ? goal < 0 ? .next : .previous : .back
        case .nothing, nil: return nil
        }
    }

    /// The system took the touch away. The needle is lowered where it is, the record runs on, and nothing is skipped.
    func cancel() -> Landing? {
        defer { grip = nil }
        watching?.cancel()
        switch grip {
        case .arm:
            player.drop()
            return .needle
        case .turning:
            coast()
            return nil
        case .pushing: return .back
        case .nothing, nil: return nil
        }
    }

    /// The record keeps some of the speed it was thrown with, and is heard to, until the motor or friction has it back.
    private func coast() {
        coasting = Task {
            let goal = player.isPlaying ? Speed.degreesPerSecond * player.speed.rate : 0
            var last = clock()
            while abs(motion.velocity - goal) > 12, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(8))
                let now = clock(), (velocity, turned) = HandTurn.coast(motion.velocity, towards: goal, for: now - last)
                motion.turn(by: turned, velocity: velocity)
                player.turnByHand(degreesPerSecond: velocity)
                last = now
            }
            if !Task.isCancelled { player.letGo() }
        }
    }

    private func watch() {
        watching?.cancel()
        watching = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(30))
                guard !Task.isCancelled, case .turning(var hand) = grip else { return }
                guard hand.rest(at: clock()) else { continue }
                motion.turn(by: 0, velocity: 0)
                player.turnByHand(degreesPerSecond: 0)
                grip = .turning(hand)
            }
        }
    }
}
