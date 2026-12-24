import Foundation
import Observation

/// A row in a finger's hand: being dragged into order, or swiped away.
///
/// It is an object and not view state for a reason. A gesture may go on calling closures that were made before the finger moved,
/// and those must still see where the row has got to. Nothing outside changes until the row is let go.
@MainActor
@Observable
final class RowCarry<ID: Hashable & Sendable> {
    /// The row that is being dragged.
    private(set) var held: ID?
    private(set) var swiped: ID?
    private(set) var swipe: CGFloat = 0
    /// How tall each row is.
    var heights: [ID: CGFloat] = [:]

    /// The order on screen while a row is held.
    private var order: [ID] = []
    private var before: [ID] = []
    /// Where the held row's top edge was when it was picked up.
    private var start: CGFloat = 0
    private var travel: CGFloat = 0

    /// A row goes if it was both moved and thrown this far. A flick alone is too easily an accident.
    static var reach: (moved: CGFloat, thrown: CGFloat) { (80, 170) }

    private func slots(_ ids: [ID]) -> RowSlots { RowSlots(heights: ids.map { heights[$0] ?? 60 }) }

    /// The rows in the order they should be shown.
    func arranged<Item: Identifiable>(_ items: [Item]) -> [Item] where Item.ID == ID {
        guard held != nil else { return items }
        // Something may have been added or have gone while a row was held.
        let known = order.compactMap { id in items.first { $0.id == id } }
        return known + items.filter { !order.contains($0.id) }
    }

    /// How far the held row must be moved from its place to stay under the finger.
    func offset(of id: ID) -> CGFloat {
        guard id == held, let index = order.firstIndex(of: id) else { return 0 }
        return start + travel - slots(order).top(of: index)
    }

    enum Step { case lifted, passed }

    /// `ids` is the order when the row is picked up, and is not looked at again.
    @discardableResult
    func drag(_ id: ID, by distance: CGFloat, among ids: [ID]) -> Step? {
        if held == nil {
            guard let index = ids.firstIndex(of: id) else { return nil }
            (held, order, before, travel) = (id, ids, ids, distance)
            start = slots(ids).top(of: index)
            return .lifted
        }
        guard id == held, let index = order.firstIndex(of: id) else { return nil }
        travel = distance
        let goal = slots(order).destination(of: index, draggedTo: start + distance)
        guard goal != index else { return nil }
        order.insert(order.remove(at: index), at: goal)
        return .passed
    }

    /// Lets go of the row and says which one it now comes before, or that it is last. Nil if it is where it was.
    func drop(at distance: CGFloat) -> (id: ID, next: ID?)? {
        guard let id = held else { return nil }
        // The last stretch may not have been reported before the finger was lifted.
        drag(id, by: distance, among: order)
        defer { cancel() }
        guard order != before, let index = order.firstIndex(of: id) else { return nil }
        return (id, order.indices.contains(index + 1) ? order[index + 1] : nil)
    }

    /// Puts the row back.
    func cancel() { (held, order, before, travel) = (nil, [], [], 0) }

    func swipe(_ id: ID, by distance: CGFloat) {
        swiped = id
        // To the right there is nothing, so it hardly gives.
        swipe = distance < 0 ? distance : distance * 0.12
    }

    /// True if it was thrown far enough to go.
    func isThrown(_ moved: CGFloat, towards predicted: CGFloat) -> Bool { moved < -Self.reach.moved && predicted < -Self.reach.thrown }

    func settle() { swipe = 0 }
}

/// Where stacked rows of different heights sit, and where one lands when dragged.
struct RowSlots: Hashable, Sendable {
    var heights: [CGFloat]

    func top(of index: Int) -> CGFloat { heights.prefix(index).reduce(0, +) }

    /// The place whose top edge is nearest the dragged row's own. Places are measured between the other rows only, so
    /// the answer doesn't depend on where the row is now and can't flicker between two places.
    func destination(of index: Int, draggedTo top: CGFloat) -> Int {
        var others = heights
        others.remove(at: index)
        var place = 0, edge: CGFloat = 0
        for (offset, height) in others.enumerated() {
            guard top > edge + height / 2 else { break }
            edge += height
            place = offset + 1
        }
        return place
    }
}
