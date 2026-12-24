import SwiftUI

/// Where things are on the home stage. Kept as plain arithmetic so that drawing and
/// touch agree on it, and so it can be tested.
struct HomeLayout: Hashable, Sendable {
    var size: CGSize

    /// How much of a neighbouring disc shows at the screen's edge.
    static let peek: CGFloat = 42
    /// The size of a neighbour next to the disc in the middle. It stands further back in the room.
    static let neighbour: CGFloat = 0.9

    var diameter: CGFloat { max(min(size.width * 0.7, size.height * 0.42, 300), 0) }
    var center: CGPoint { CGPoint(x: size.width / 2, y: diameter / 2 + size.height * 0.12) }
    /// From one disc's centre to the next.
    var spacing: CGFloat { max(size.width / 2 + diameter / 2 - Self.peek, 1) }
    var captionTop: CGFloat { center.y + diameter / 2 + size.height * 0.066 }
    /// The row of points a counted habit's edge is turned along.
    var dialRadius: CGFloat { diameter / 2 + 17 }

    func center(ofPage page: Int, at position: CGFloat) -> CGPoint {
        CGPoint(x: center.x + (CGFloat(page) - position) * spacing, y: center.y)
    }

    func isOnDisc(_ point: CGPoint) -> Bool { distance(to: point) <= diameter / 2 }

    /// A finger already holding a disc may stray a little past its edge.
    func isNearDisc(_ point: CGPoint) -> Bool { distance(to: point) <= diameter / 2 + 28 }

    /// The outer part of the disc and a little beyond it: 44 points deep, or a finger's width.
    func isOnDial(_ point: CGPoint) -> Bool {
        abs(distance(to: point) - (dialRadius - 5)) <= Metrics.target / 2 + 4
    }

    /// The touch as a place on the disc's face.
    func focus(at point: CGPoint) -> UnitPoint {
        UnitPoint(x: (point.x - center.x) / diameter + 0.5, y: (point.y - center.y) / diameter + 0.5)
    }

    /// Clockwise from the top, in turns.
    func turn(at point: CGPoint) -> Double {
        let angle = atan2(point.x - center.x, center.y - point.y) / (2 * .pi)
        return angle < 0 ? angle + 1 : angle
    }

    /// Which page a drag settles on. A flick moves one page however short it is, and no
    /// drag moves more than one.
    func page(from start: Int, dragged: CGFloat, predicted: CGFloat, count: Int) -> Int {
        let travel = abs(predicted) > abs(dragged) ? predicted : dragged
        let step = abs(travel) > spacing * 0.32 ? (travel < 0 ? 1 : -1) : 0
        return min(max(start + step, 0), max(count - 1, 0))
    }

    private func distance(to point: CGPoint) -> CGFloat {
        hypot(point.x - center.x, point.y - center.y)
    }
}

/// Turning a dial by relative movement, so that taking hold of it anywhere never makes it jump.
struct DialTurn: Hashable, Sendable {
    var goal: Int
    /// In units of the goal, with fractions.
    private(set) var value: Double
    private var lastTurn: Double

    init(goal: Int, amount: Int, turn: Double) {
        self.goal = goal
        value = Double(amount)
        lastTurn = turn
    }

    var amount: Int { Int(value.rounded()) }

    mutating func move(to turn: Double) {
        var delta = turn - lastTurn
        // Crossing the top is a small step, not most of a turn back.
        if delta > 0.5 { delta -= 1 }
        if delta < -0.5 { delta += 1 }
        lastTurn = turn
        value = min(max(value + delta * Double(goal), 0), Double(goal))
    }
}
