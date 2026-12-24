import Foundation

/// How fast a page runs under a finger that is carrying something near its edge.
enum EdgePull {
    /// How near.
    static let reach = 84.0
    static let fastest = 620.0

    /// Points a second, downwards. Slow at first, so that a finger that only brushes the edge loses nothing.
    static func speed(at y: Double, top: Double, bottom: Double) -> Double {
        guard bottom - top > reach * 2 else { return 0 }
        let near = max(top + reach - y, 0), far = max(y - (bottom - reach), 0)
        let depth = min(max(near, far) / reach, 1)
        return (far > 0 ? 1 : -1) * fastest * depth * depth
    }
}
