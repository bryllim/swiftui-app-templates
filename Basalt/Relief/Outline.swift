import CoreGraphics
import Foundation

/// The outline of a pebble seen from above, and the rings a rake leaves round it.
///
/// The edge is a circle pushed in and out by three slow waves. Rings follow the stone
/// closely at first and forget its shape as they get further away, as they do when a person
/// walks round it with a rake.
public struct Outline: Hashable, Sendable {
    /// Half the stone's mean width, in points.
    public var radius: Float
    /// How far the edge is pushed out, as a share of the radius: two bumps, three bumps, four.
    var two: SIMD2<Float>
    var three: SIMD2<Float>
    var four: SIMD2<Float>

    public init(radius: CGFloat, two: SIMD2<Float>, three: SIMD2<Float>, four: SIMD2<Float> = .zero) {
        self.radius = Float(radius)
        self.two = two
        self.three = three
        self.four = four
    }

    /// How quickly rings turn into circles: at this many radii out, half the shape is gone.
    private static let memory: Float = 1.5

    /// How far the edge stands out from the mean circle in a direction, in points.
    @inline(__always)
    func push(_ c: Float, _ s: Float) -> Float {
        let c2 = c * c - s * s, s2 = 2 * c * s
        let c3 = c2 * c - s2 * s, s3 = s2 * c + c2 * s
        let c4 = c2 * c2 - s2 * s2, s4 = 2 * c2 * s2
        return radius * (two.x * c2 + two.y * s2 + three.x * c3 + three.y * s3 + four.x * c4 + four.y * s4)
    }

    @inline(__always)
    private func fade(_ distance: Float) -> Float {
        let far = max(distance, 0) / (radius * Self.memory)
        return 1 / (1 + far * far)
    }

    /// Which ring a point lies on, as a distance from the stone's edge. Negative is on the stone.
    @inline(__always)
    func distance(_ x: Float, _ y: Float) -> Float {
        let length = (x * x + y * y).squareRoot()
        guard length > 0.001 else { return -radius }
        let push = push(x / length, y / length)
        let first = length - radius - push * fade(length - radius)
        return length - radius - push * fade(first)
    }

    /// The ring at a distance from the stone's edge, as a closed line round `centre` that starts
    /// at the top and runs clockwise.
    public func ring(at distance: CGFloat, centre: CGPoint, steps: Int = 180) -> Path2 {
        let reach = Float(distance), keep = fade(reach)
        return Path2(points: (0..<steps).map { step in
            let angle = Float(step) / Float(steps) * 2 * .pi - .pi / 2
            let c = cos(angle), s = sin(angle)
            let length = CGFloat(radius + reach + push(c, s) * keep)
            return CGPoint(x: centre.x + CGFloat(c) * length, y: centre.y + CGFloat(s) * length)
        })
    }

    /// The furthest the edge gets from the middle.
    var extent: Float {
        let reach = ((two * two).sum().squareRoot() + (three * three).sum().squareRoot() + (four * four).sum().squareRoot())
        return radius * (1 + reach)
    }
}

/// A run of points. This module draws no paths itself, so it leaves the choice of path type to the app.
public struct Path2: Hashable, Sendable {
    public var points: [CGPoint]
}
