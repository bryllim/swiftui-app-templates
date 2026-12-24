import Foundation

/// The arithmetic of turning a record with a finger. Angles are in degrees and grow clockwise, as the record turns.
struct HandTurn: Sendable, Hashable {
    /// Where the finger is, seen from the spindle.
    private(set) var bearing: Double
    /// Degrees a second, with the shake taken out.
    private(set) var velocity: Double
    /// Movement not yet counted towards the speed, because it came too soon after the last to divide by.
    private var pending = 0.0
    private var counted: TimeInterval
    private var moved: TimeInterval

    /// Touches that arrive closer together than this say nothing reliable about speed.
    private static let soonest = 0.006
    /// A finger that has not moved for this long is holding the record still.
    static let patience = 0.05
    /// How quickly a record that was thrown settles, as a share of the difference each second.
    private static let drag = 3.4

    init(bearing: Double, velocity: Double, at time: TimeInterval) {
        (self.bearing, self.velocity, counted, moved) = (bearing, velocity, time, time)
    }

    /// Follows the finger and says how far the record turned.
    mutating func move(to new: Double, at time: TimeInterval) -> Double {
        let turned = Self.shortest(new - bearing), passed = time - counted
        (bearing, moved) = (new, time)
        pending += turned
        if passed >= Self.soonest {
            // Fingers shake. Following two thirds of each change keeps the pitch steady without feeling late.
            velocity = velocity * 0.34 + pending / passed * 0.66
            (pending, counted) = (0, time)
        }
        return turned
    }

    /// Nothing is reported while a finger is still, so the record has to be told to stop. True when it has just been stopped.
    mutating func rest(at time: TimeInterval) -> Bool {
        guard velocity != 0, time - moved > Self.patience else { return false }
        (velocity, pending, counted) = (0, 0, time)
        return true
    }

    /// The short way round between two bearings: from 350 to 10 is 20, not -340.
    static func shortest(_ degrees: Double) -> Double { degrees - (degrees / 360).rounded() * 360 }

    static func bearing(of point: CGPoint, from spindle: CGPoint) -> Double { atan2(point.y - spindle.y, point.x - spindle.x) * 180 / .pi }

    /// A thrown record on its way back to the speed of the motor, or to a stop.
    static func coast(_ velocity: Double, towards goal: Double, for seconds: Double) -> (velocity: Double, turned: Double) {
        let left = exp(-seconds * drag)
        // The exact distance and not speed times time, so it lands in the same place at any frame rate.
        return (goal + (velocity - goal) * left, goal * seconds + (velocity - goal) * (1 - left) / drag)
    }
}
