import simd

/// The outline a lathe turns: half a cross-section, in centimetres, from the middle of the foot,
/// out and up the side, over the rim and back down inside. The solid is on the left of the line.
public struct Profile: Sendable {
    public struct Knot: Sendable {
        var at: V2
        /// Nil lets the curve flow through. Otherwise the line breaks here and the corner is rounded by this much.
        var corner: Float?

        /// Radius from the axis, then height.
        public static func flow(_ radius: Float, _ height: Float) -> Knot { Knot(at: V2(radius, height), corner: nil) }
        public var height: Float { at.y }

        public static func edge(_ radius: Float, _ height: Float, round: Float = 0.1) -> Knot { Knot(at: V2(radius, height), corner: round) }
    }

    struct Sample {
        var at: V2
        var normal: V2
        /// Distance along the outline.
        var along: Float
        /// Positive where the outline bulges, negative in hollows, per centimetre.
        var bend: Float
    }

    var knots: [Knot]

    public init(_ knots: [Knot]) { self.knots = knots }

    /// Walks the outline, closer together where it bends.
    func samples(spacing: Float) -> [Sample] {
        let line = Self.rounded(runs())
        guard line.count > 2 else { return [] }

        // Direction at each fine point, then keep a point whenever it has turned or travelled enough.
        var kept: [V2] = [line[0]]
        var lastDirection = simd_normalize(line[1] - line[0]), travelled: Float = 0
        for i in 1..<line.count - 1 {
            travelled += simd_distance(line[i], line[i - 1])
            let direction = simd_normalize(line[i + 1] - line[i])
            if travelled > spacing || (simd_dot(direction, lastDirection) < 0.9988 && travelled > spacing * 0.04) {
                kept.append(line[i])
                travelled = 0
                lastDirection = direction
            }
        }
        kept.append(line[line.count - 1])

        var along: Float = 0
        var result: [Sample] = []
        result.reserveCapacity(kept.count)
        for i in kept.indices {
            let back = i == 0 ? kept[i + 1] - kept[i] : kept[i] - kept[i - 1]
            let ahead = i == kept.count - 1 ? back : kept[i + 1] - kept[i]
            let (a, b) = (simd_length(back), simd_length(ahead))
            // Each side counts for more the shorter it is, or long flats would bend at their ends.
            let tangent = simd_normalize(back / max(a * a, 1e-8) + ahead / max(b * b, 1e-8))
            if i > 0 { along += a }
            let turned = (back.x * ahead.y - back.y * ahead.x) / max(a * b, 1e-8)
            result.append(Sample(at: kept[i], normal: V2(tangent.y, -tangent.x), along: along, bend: turned / max((a + b) / 2, 1e-4)))
        }
        // On the axis a smooth surface faces straight up or down.
        if result[0].at.x < 1e-4 { result[0].normal = V2(0, result[0].normal.y < 0 ? -1 : 1) }
        if let last = result.last, last.at.x < 1e-4 { result[result.count - 1].normal = V2(0, last.normal.y < 0 ? -1 : 1) }
        return result
    }

    /// Splits at the corners and draws each stretch as a curve with no kinks in how it bends,
    /// because a gloss highlight shows every one.
    private func runs() -> [(points: [V2], corner: Float)] {
        var runs: [(points: [V2], corner: Float)] = []
        var current: [V2] = []
        for (index, knot) in knots.enumerated() {
            current.append(knot.at)
            if index > 0, let corner = knot.corner, index < knots.count - 1 {
                runs.append((Spline.through(current, steps: 40), corner))
                current = [knot.at]
            }
        }
        if current.count > 1 { runs.append((Spline.through(current, steps: 40), 0)) }
        return runs
    }

    /// Joins the stretches, cutting each corner back and bridging the gap with a small curve.
    private static func rounded(_ runs: [(points: [V2], corner: Float)]) -> [V2] {
        var line: [V2] = []
        var start = runs.first?.points.first ?? .zero
        for index in runs.indices {
            var points = runs[index].points
            if index > 0 { points = trim(points, front: true, by: runs[index - 1].corner) }
            if index < runs.count - 1 { points = trim(points, front: false, by: runs[index].corner) }
            if index > 0, let next = points.first {
                let pivot = runs[index].points[0]
                for step in 1..<12 {
                    let t = Float(step) / 12
                    line.append((1 - t) * (1 - t) * start + 2 * (1 - t) * t * pivot + t * t * next)
                }
            }
            line += points
            start = points.last ?? start
        }
        return line
    }

    private static func trim(_ points: [V2], front: Bool, by amount: Float) -> [V2] {
        let ordered = front ? points : points.reversed()
        let total = zip(ordered, ordered.dropFirst()).reduce(Float(0)) { $0 + simd_distance($1.0, $1.1) }
        var left = min(amount, total * 0.45)
        var result = ordered[...]
        while result.count > 2, let a = result.first, let b = result.dropFirst().first {
            let step = simd_distance(a, b)
            if step > left {
                result[result.startIndex] = a + (b - a) * (left / max(step, 1e-6))
                break
            }
            left -= step
            result = result.dropFirst()
        }
        return front ? Array(result) : result.reversed()
    }
}

/// A natural cubic spline through points in any number of dimensions.
enum Spline {
    static func through<P: SIMD>(_ points: [P], steps: Int) -> [P] where P.Scalar == Float {
        guard points.count > 2 else {
            return points.count < 2 ? points : (0...steps).map { points[0] + (points[1] - points[0]) * (Float($0) / Float(steps)) }
        }
        let n = points.count
        var h = [Float](repeating: 0, count: n - 1)
        for i in 0..<n - 1 {
            let d = points[i + 1] - points[i]
            h[i] = max((d * d).sum().squareRoot(), 1e-4)
        }
        // Solve for the second derivatives.
        var bends = [P](repeating: .zero, count: n), upper = [Float](repeating: 0, count: n), right = [P](repeating: .zero, count: n)
        for i in 1..<n - 1 {
            let slopes = (points[i + 1] - points[i]) / h[i] - (points[i] - points[i - 1]) / h[i - 1]
            let pivot = 2 * (h[i - 1] + h[i]) - h[i - 1] * upper[i - 1]
            upper[i] = h[i] / pivot
            right[i] = (slopes * 6 - right[i - 1] * h[i - 1]) / pivot
        }
        for i in stride(from: n - 2, to: 0, by: -1) { bends[i] = right[i] - bends[i + 1] * upper[i] }

        var result: [P] = []
        for i in 0..<n - 1 {
            for step in 0..<steps {
                let t = Float(step) / Float(steps) * h[i], r = h[i] - t
                let curve = (bends[i] * (r * r * r) + bends[i + 1] * (t * t * t)) / (6 * h[i])
                result.append(curve + (points[i] / h[i] - bends[i] * (h[i] / 6)) * r + (points[i + 1] / h[i] - bends[i + 1] * (h[i] / 6)) * t)
            }
        }
        result.append(points[n - 1])
        return result
    }
}
