import CoreGraphics

/// A smooth line through points that never overshoots them (monotone cubic, Fritsch–Carlson).
/// An ordinary spline would dip below zero before an expensive day and report money lost early.
struct SmoothCurve {
    private let points: [CGPoint]
    private let slopes: [CGFloat]

    /// Points must be in order of x.
    init(_ points: [CGPoint]) {
        self.points = points
        guard points.count > 1 else {
            slopes = points.map { _ in 0 }
            return
        }
        let steps = zip(points, points.dropFirst()).map { a, b in
            (b.y - a.y) / max(b.x - a.x, .ulpOfOne)
        }
        var slopes = [steps[0]]
        for (before, after) in zip(steps, steps.dropFirst()) {
            // Flat at every turning point. Elsewhere the average of both sides, which runs on smoothly
            // from day to day, held to three times the gentler one so the line cannot overshoot.
            let gentler = min(abs(before), abs(after))
            let average = (before + after) / 2
            slopes.append(before * after <= 0 ? 0 : min(max(average, -3 * gentler), 3 * gentler))
        }
        slopes.append(steps[steps.count - 1])
        self.slopes = slopes
    }

    var end: CGPoint { points.last ?? .zero }

    func y(at x: CGFloat) -> CGFloat {
        guard let first = points.first, let last = points.last else { return 0 }
        if x <= first.x { return first.y }
        if x >= last.x { return last.y }
        let next = points.firstIndex { $0.x > x } ?? points.count - 1
        let (a, b) = (points[next - 1], points[next])
        let width = b.x - a.x
        let t = (x - a.x) / width
        let (t2, t3) = (t * t, t * t * t)
        return a.y * (2 * t3 - 3 * t2 + 1)
            + slopes[next - 1] * width * (t3 - 2 * t2 + t)
            + b.y * (3 * t2 - 2 * t3)
            + slopes[next] * width * (t3 - t2)
    }
}
