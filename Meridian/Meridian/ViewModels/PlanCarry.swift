import Foundation
import Observation

/// Something on the plan being carried to another time.
///
/// The gesture keeps no figures of its own. It says how far the finger has gone, and everything else is worked
/// out here from where things are at that moment.
@MainActor
@Observable
final class PlanCarry {
    enum Step { case lifted, ticked }

    private(set) var item: TripItem?
    /// How far down the page it has come: with the finger, and with the page running under it.
    private(set) var distance = 0.0
    /// How much later it would be if it were put down now.
    private(set) var minutes = 0
    @ObservationIgnored private var finger = 0.0
    @ObservationIgnored private var scrolled = 0.0

    /// - Returns: What there is to feel, if anything.
    @discardableResult
    func drag(_ next: TripItem, by distance: Double, in content: PlanContent) -> Step? {
        if item?.id != next.id {
            (item, minutes, scrolled, finger, self.distance) = (next, 0, 0, distance, distance)
            return .lifted
        }
        finger = distance
        return follow(in: content)
    }

    @discardableResult
    func scroll(by distance: Double, in content: PlanContent) -> Step? {
        scrolled += distance
        return follow(in: content)
    }

    private func follow(in content: PlanContent) -> Step? {
        guard let item else { return nil }
        distance = finger + scrolled
        let next = content.minutes(moving: item, by: distance)
        guard next != minutes else { return nil }
        minutes = next
        return .ticked
    }

    /// - Parameter distance: Where the finger was lifted, or nothing if the touch was taken away.
    /// - Returns: What was carried and how much later it is now, unless it is back where it was.
    func putDown(at distance: Double?, in content: PlanContent) -> (item: TripItem, minutes: Int)? {
        defer { (item, self.distance, minutes) = (nil, 0, 0) }
        guard let item, let distance else { return nil }
        finger = distance
        _ = follow(in: content)
        return minutes == 0 ? nil : (item, minutes)
    }
}
