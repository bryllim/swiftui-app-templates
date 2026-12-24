import Foundation

/// The moving parts of the deck, which have weight: the platter runs up and slows down, the arm swings and is lowered,
/// the lamp warms and fades. Stepped once a frame while anything is moving, and left alone when nothing is.
@MainActor
final class DeckMotion {
    struct Aim: Equatable {
        /// Degrees a second. Nil while a hand has the record.
        var spin: Double?
        var arm: Double
        /// The needle is being held off the record.
        var isUp: Bool
        var light: Double
    }

    private(set) var angle = 0.0
    private(set) var velocity = 0.0
    private(set) var arm: Double?
    private(set) var lift = 0.0
    private(set) var light = 1.0
    private var armSpeed = 0.0
    private var last: Date?

    /// Brings everything up to a moment. Asking twice about the same moment changes nothing.
    func step(to date: Date, aim: Aim, isInstant: Bool = false) {
        let time = min(max(date.timeIntervalSince(last ?? date), 0), 0.05)
        last = date
        guard let now = arm, !isInstant else {
            (arm, armSpeed, lift, light) = (aim.arm, 0, aim.isUp ? 1 : 0, aim.light)
            if let spin = aim.spin { velocity = spin; angle += spin * time }
            return
        }
        guard time > 0 else { return }
        if let spin = aim.spin {
            // Starting takes half a second. Stopping takes longer, because only friction does it.
            velocity += (spin - velocity) * (1 - exp(-time * (abs(spin) > abs(velocity) ? 5.5 : 3.6)))
            if abs(spin - velocity) < 0.4 { velocity = spin }
            angle = (angle + velocity * time).truncatingRemainder(dividingBy: 360)
        }
        // The arm is a weight on a damped spring, and it only travels when it is up.
        let away = aim.arm - now, isTravelling = abs(away) > 0.012
        lift = approach(lift, isTravelling || aim.isUp ? 1 : 0, time * (isTravelling || aim.isUp ? 9 : 4.5))
        let stiffness = aim.isUp ? 26.0 : 8.5
        armSpeed += (away * stiffness * stiffness - 2 * stiffness * armSpeed) * time
        arm = now + armSpeed * time
        light = approach(light, aim.light, time * (aim.light > light ? 4 : 1.4))
    }

    /// A hand turning the record.
    func turn(by degrees: Double, velocity: Double) {
        angle = (angle + degrees).truncatingRemainder(dividingBy: 360)
        self.velocity = velocity
    }

    /// Nothing would move if it were stepped again.
    func isResting(at aim: Aim) -> Bool {
        guard let arm, let spin = aim.spin, spin == 0 else { return false }
        return abs(velocity) < 0.5 && abs(arm - aim.arm) < 0.0008 && abs(armSpeed) < 0.002 && abs(lift - (aim.isUp ? 1 : 0)) < 0.01 && abs(light - aim.light) < 0.01
    }

    private func approach(_ value: Double, _ goal: Double, _ share: Double) -> Double { value + (goal - value) * min(max(share, 0), 1) }
}
