import CoreGraphics
import simd

/// A long lens a little above the table.
struct Lens {
    let middle: V3
    let distance: Float
    let back: V3
    let up: V3
    /// Pixels per centimetre at the axis.
    var scale: Float = 1
    /// Where the middle of the object lands in the picture.
    var centre = V2.zero

    init(middle: V3, radius: Float, pitch: Float) {
        self.middle = middle
        distance = radius * 9
        back = V3(0, sinf(pitch), cosf(pitch))
        up = V3(0, cosf(pitch), -sinf(pitch))
    }

    var eye: V3 { middle + back * distance }

    /// Across, down, and distance towards the camera.
    @inline(__always) func project(_ p: V3) -> V3 {
        let q = p - middle, near = simd_dot(q, back), k = scale * distance / (distance - near)
        return V3(centre.x + q.x * k, centre.y - simd_dot(q, up) * k, near)
    }

    /// Where the line through a pixel meets the table. Nil at or above the horizon.
    @inline(__always) func table(_ x: Float, _ y: Float) -> V3? {
        let ray = V3((x - centre.x) / scale, 0, 0) - up * ((y - centre.y) / scale) - back * distance
        guard ray.y < -1e-4 else { return nil }
        return eye - ray * (eye.y / ray.y)
    }
}

/// How the object fills its frame.
public enum Fit: Sendable, Hashable {
    /// Its outline touches the frame.
    case tight
    /// Centred on its own axis, at a size that holds while it turns.
    case turning
}

/// One picture to take.
public struct Shot: Sendable {
    public var studio: Studio
    /// The object's angle, and how far the lights have been carried round, in radians.
    public var yaw: Float
    public var light: Float
    /// The frame the object fits, in pixels, and the room left round it for its shadow.
    public var frame: CGSize
    public var margin: CGFloat
    public var fit: Fit
    public var standsOnTable: Bool

    public init(studio: Studio, yaw: Float, light: Float = 0, frame: CGSize, margin: CGFloat, fit: Fit = .tight, standsOnTable: Bool = true) {
        (self.studio, self.yaw, self.light, self.frame, self.margin) = (studio, yaw, light, frame, margin)
        (self.fit, self.standsOnTable) = (fit, standsOnTable)
    }
}
