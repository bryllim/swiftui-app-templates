import simd

/// One solid of an object: something turned on a lathe, or a rod bent along a line.
public struct Part: Sendable {
    /// Pulls a turned shape out of round: takes the angle, height and radius, gives the new radius.
    public typealias Pull = @Sendable (_ angle: Float, _ height: Float, _ radius: Float) -> Float

    public struct Bead: Sendable {
        var at: V3
        var radius: Float
        public init(_ x: Float, _ y: Float, _ z: Float, r: Float) { (at, radius) = (V3(x, y, z), r) }
    }

    enum Shape: Sendable {
        case turned(Profile, pull: Pull?)
        /// `flatness` below 1 makes a strap: thinner across the bend than along it.
        case rod([Bead], flatness: Float)
    }

    var shape: Shape
    var material: Material
    /// Leans the part by this much about the x axis, then the z axis, before it is moved into place.
    var lean = V2.zero
    var move = V3.zero

    public static func turned(_ knots: [Profile.Knot], _ material: Material, pull: Pull? = nil) -> Part {
        Part(shape: .turned(Profile(knots), pull: pull), material: material)
    }

    public static func rod(_ beads: [Bead], _ material: Material, flatness: Float = 1) -> Part {
        Part(shape: .rod(beads, flatness: flatness), material: material)
    }

    public func moved(_ x: Float, _ y: Float, _ z: Float) -> Part {
        var part = self
        part.move += V3(x, y, z)
        return part
    }

    /// Radians.
    public func leaning(x: Float = 0, z: Float = 0) -> Part {
        var part = self
        part.lean = V2(x, z)
        return part
    }
}

/// A light inside the object, for lamps and candles.
public struct Lamp: Sendable {
    var at: V3
    var strength: Float
    public init(_ x: Float, _ y: Float, _ z: Float, strength: Float) { (at, self.strength) = (V3(x, y, z), strength) }
}

/// A finished object in centimetres, standing on y = 0 and turning about the y axis. Its front faces +z.
public struct Prop: Sendable {
    public var parts: [Part]
    public var lamps: [Lamp]
    /// How far above the table the camera looks from, in radians.
    public var pitch: Float

    public init(_ parts: [Part], lamps: [Lamp] = [], pitch: Float = 0.16) {
        self.parts = parts
        self.lamps = lamps
        self.pitch = pitch
    }

    public var materials: [Material] { parts.map(\.material) }
}
