import CoreGraphics
import simd

/// Everything about the instrument that does not change while it turns: how many rings it has, what is
/// engraved on them, and what is drawn on the globe. Lengths are in outer radii of the largest ring.
public struct Instrument: Sendable {
    public var rings: [Ring]
    public var globe: Globe?
    public var finish: Finish

    public init(rings: [Ring], globe: Globe?, finish: Finish) {
        (self.rings, self.globe, self.finish) = (rings, globe, finish)
    }
}

/// One ring. Its section is a flat bar with its four corners cut at 45 degrees.
public struct Ring: Sendable {
    public var outer: Float
    public var inner: Float
    public var halfThickness: Float
    public var bevel: Float
    public var scale: Scale
    /// Words and figures cut into the face.
    public var engraving: Engraving?

    public init(outer: Float, inner: Float, halfThickness: Float, bevel: Float, scale: Scale, engraving: Engraving? = nil) {
        (self.outer, self.inner, self.halfThickness, self.bevel) = (outer, inner, halfThickness, bevel)
        (self.scale, self.engraving) = (scale, engraving)
    }
}

/// The graduations round a ring.
public struct Scale: Sendable, Equatable {
    /// Lines in a full turn. None at all leaves the face plain.
    public var count: Int
    /// Every so many lines is a long one, and every so many a middling one.
    public var long: Int
    public var middle: Int
    /// How much of the turn, from the top, is filled with bright metal. The rest is cut but left dark.
    public var filled: Float
    /// Where the coloured index sits, as a share of a turn, if there is one.
    public var index: Float?

    public init(count: Int, long: Int, middle: Int, filled: Float = 1, index: Float? = nil) {
        (self.count, self.long, self.middle, self.filled, self.index) = (count, long, middle, filled, index)
    }

    public static let plain = Scale(count: 0, long: 1, middle: 1)
}

/// The sphere in the middle, in the Earth's own directions: x through 0° 0°, y through 0° 90° E, z through the north pole.
public struct Globe: Sendable, Equatable {
    public struct Leg: Sendable, Equatable {
        public var from: SIMD3<Float>
        public var to: SIMD3<Float>
        public var isNext: Bool

        public init(from: SIMD3<Float>, to: SIMD3<Float>, isNext: Bool) {
            (self.from, self.to, self.isNext) = (from, to, isNext)
        }
    }

    public var radius: Float
    public var sun: SIMD3<Float>
    public var legs: [Leg]
    /// 0 to 1: how brightly the route is lit.
    public var glow: Float
    /// Whether to draw the lines of longitude and latitude. They are only noise on a very small globe.
    public var hasGrid: Bool

    /// A light over one place, brighter than the route.
    public var here: SIMD3<Float>?

    public init(radius: Float, sun: SIMD3<Float>, legs: [Leg], glow: Float = 1, hasGrid: Bool = true, here: SIMD3<Float>? = nil) {
        (self.radius, self.sun, self.legs, self.glow, self.hasGrid, self.here) = (radius, sun, legs, glow, hasGrid, here)
    }
}

/// Where everything points at one moment. Orientations turn a part's own directions into the camera's:
/// x to the right, y up, z towards the viewer.
public struct Pose: Sendable, Equatable {
    public var rings: [simd_quatf]
    public var globe: simd_quatf
    /// 0 to 1: how much of the studio's light is on.
    public var light: Float

    public init(rings: [simd_quatf], globe: simd_quatf, light: Float = 1) {
        (self.rings, self.globe, self.light) = (rings, globe, light)
    }

    /// The pose a real set of gimbals takes. Each ring turns on two pins in the one outside it, and every
    /// pair of pins is a quarter turn from the last. With every angle at nought the rings lie in one plane.
    public init(frame: simd_quatf, angles: [Float], globe: simd_quatf, light: Float = 1) {
        var rings = [frame]
        for (index, angle) in angles.enumerated() {
            let axis: SIMD3<Float> = index.isMultiple(of: 2) ? [1, 0, 0] : [0, 1, 0]
            rings.append((rings[index] * simd_quatf(angle: angle, axis: axis)).normalized)
        }
        self.init(rings: rings, globe: globe, light: light)
    }
}

/// What the metal is.
public enum Finish: Sendable, Hashable {
    /// Dark anodised aluminium on black, graduations cut through to bright metal.
    case graphite
    /// Bare turned aluminium on white, graduations filled with black.
    case bare
}
