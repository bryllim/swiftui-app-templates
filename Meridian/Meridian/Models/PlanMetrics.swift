import Foundation

/// How tall things are on the plan, in points. The view scales these with the text size.
struct PlanMetrics: Hashable, Sendable {
    /// An hour in which something happens.
    var hour = 24.0
    /// An hour in which nothing does. Its ticks stand closer, which is how the ruler says it has been folded.
    var idleHour = 5.0
    var idleMinimum = 18.0
    var idleMaximum = 62.0
    /// Room for an item's words, whatever its length.
    var itemMinimum = 54.0
    var pointItem = 54.0
    var checkout = 44.0
    var dayHeader = 74.0
    var clockChange = 46.0
    /// Under an item with a note about it.
    var note = 24.0
    /// A day with nothing on it.
    var freeDay = 84.0
    /// The middle of anything long runs at this many points an hour, once `openEnds` hours at each end are past.
    var foldedHour = 8.0
    static let longest = 4.0, openEnds = 1.5

    /// Room for text this much larger than usual. Hours grow too, so that lengths still compare.
    /// - Parameter isStacked: Whether times stand above titles instead of beside them, which takes more height.
    init(scale: Double = 1, isStacked: Bool = false) {
        hour *= scale
        idleHour *= scale
        itemMinimum *= scale
        pointItem *= scale
        checkout *= scale
        dayHeader *= scale
        clockChange *= scale
        note *= scale
        freeDay *= scale
        foldedHour *= scale
        guard isStacked else { return }
        itemMinimum *= 1.75
        pointItem *= 1.75
        checkout *= 2
        clockChange *= 2.2
        note *= 2
        freeDay *= 1.7
    }

    /// How tall something this long is. The first four hours are to scale and the rest at a third of it.
    func height(hours: Double) -> Double {
        hours <= Self.longest ? hours * hour : Self.openEnds * 2 * hour + (hours - Self.openEnds * 2) * foldedHour
    }
}
