import simd

/// One ring, ready to be looked at from one place. All of it is in the ring's own directions.
struct RingFrame {
    var outer: Float, inner: Float, half: Float, bevel: Float
    /// Where the camera is, and how a ray's direction changes with the pixel.
    var eye: V3, right: V3, up: V3, ahead: V3
    /// Towards the lamp, and towards the softer lamp that shades the backdrop.
    var lamp: V3, over: V3
    var turnX: V3, turnY: V3, turnZ: V3
    /// The side the camera is on: 1, -1, or 0 when it looks along the plane and sees neither face.
    var side: Float
    var eyeFlat: Float
    var count: Float, long: Int32, middle: Int32, filled: Float, index: Float
    var sheen: UnsafePointer<Sheen.Entry>
    var turning: UnsafePointer<Float>
    var strip: UnsafePointer<UInt8>?
    var stripWidth: Int32, stripHeight: Int32, stripLow: Float, stripHigh: Float
    var number: UInt8

    @inline(__always) func local(_ v: V3) -> V3 { V3(simd_dot(v, turnX), simd_dot(v, turnY), simd_dot(v, turnZ)) }
    @inline(__always) func world(_ v: V3) -> V3 { turnX * v.x + turnY * v.y + turnZ * v.z }
    @inline(__always) func ray(_ x: Float, _ y: Float) -> V3 { right * x + up * y + ahead }
}

/// A pair of pins on one line through the middle, joining a ring to the one inside it.
struct PinFrame {
    var axis: V3
    var from: Float, to: Float, radius: Float
    /// A wider seat where the pin meets the outer ring.
    var seat: Float, seatRadius: Float
}

/// The whole instrument, posed and lit, for one picture. It owns the tables that the ring frames point into.
struct Rig {
    /// How far the camera is from the middle. Near enough to feel the depth of a ring, far enough not to bulge.
    static let distance: Float = 5.4

    let rings: Bench<RingFrame>
    let pins: Bench<PinFrame>
    let globe: Globe?
    let globeTurn: simd_float3x3
    let studio: Studio
    let metal: Metal
    let light: Float
    private let sheens: [Bench<Sheen.Entry>]
    private let turnings: [Bench<Float>]
    private let strips: [Engraving?]

    init(_ instrument: Instrument, pose: Pose) {
        let studio = Studio(isBare: instrument.finish == .bare), metal = Metal(instrument.finish)
        let eye = V3(0, 0, Self.distance)
        let over = simd_normalize(V3(-0.24, 0.36, 0.9))
        var frames: [RingFrame] = [], sheens: [Bench<Sheen.Entry>] = [], turnings: [Bench<Float>] = [], pins: [PinFrame] = []
        for (number, ring) in instrument.rings.enumerated() where number < pose.rings.count {
            let turn = simd_float3x3(pose.rings[number])
            let back = turn.transpose
            let local = back * eye
            let side: Float = local.z > ring.halfThickness ? 1 : (local.z < -ring.halfThickness ? -1 : 0)
            let sheen = Bench(Sheen.table(ring: ring, turn: turn, side: side == 0 ? 1 : side, eye: eye, studio: studio, metal: metal, light: pose.light))
            let turning = Bench(Self.latheMarks(seed: number, strength: metal.turning))
            sheens.append(sheen)
            turnings.append(turning)
            frames.append(RingFrame(
                outer: ring.outer, inner: ring.inner, half: ring.halfThickness, bevel: ring.bevel,
                eye: local, right: back * V3(1, 0, 0), up: back * V3(0, 1, 0), ahead: back * V3(0, 0, -Self.distance),
                lamp: back * Studio.key, over: back * over, turnX: turn.columns.0, turnY: turn.columns.1, turnZ: turn.columns.2,
                side: side, eyeFlat: local.x * local.x + local.y * local.y,
                count: Float(ring.scale.count), long: Int32(max(ring.scale.long, 1)), middle: Int32(max(ring.scale.middle, 1)),
                filled: ring.scale.filled, index: ring.scale.index ?? -1,
                sheen: UnsafePointer(sheen.base), turning: UnsafePointer(turning.base),
                strip: ring.engraving.map { UnsafePointer($0.ink.base) },
                stripWidth: Int32(ring.engraving?.width ?? 0), stripHeight: Int32(ring.engraving?.height ?? 0),
                stripLow: ring.engraving?.low ?? 0, stripHigh: ring.engraving?.high ?? 1, number: UInt8(number)))
            let within = number + 1 < instrument.rings.count ? instrument.rings[number + 1].outer : instrument.globe?.radius
            if let within {
                // The same quarter turns as `Pose.init(frame:angles:globe:)`.
                let axis = number.isMultiple(of: 2) ? turn.columns.0 : turn.columns.1
                let thick = ring.halfThickness * 0.42
                pins.append(PinFrame(axis: axis, from: within - 0.004, to: ring.inner + 0.004, radius: thick,
                                     seat: ring.inner - (ring.inner - within) * 0.34, seatRadius: thick * 1.75))
            }
        }
        rings = Bench(frames)
        self.pins = Bench(pins)
        globe = instrument.globe
        globeTurn = simd_float3x3(pose.globe)
        (self.studio, self.metal, self.sheens, self.turnings) = (studio, metal, sheens, turnings)
        light = pose.light
        strips = instrument.rings.map(\.engraving)
    }

    /// Uneven brightness across a face, the same all the way round, as a cutting tool leaves it.
    static let latheSteps = 192
    private static func latheMarks(seed: Int, strength: Float) -> [Float] {
        var state = UInt32(truncatingIfNeeded: seed &* 7919 &+ 17)
        func next() -> Float {
            state = state &* 1_664_525 &+ 1_013_904_223
            return Float(state >> 8) / Float(1 << 24) - 0.5
        }
        var slow: Float = 0
        return (0...latheSteps).map { _ in
            slow = slow * 0.8 + next() * 0.5
            return 1 + (next() * 0.7 + slow) * strength
        }
    }
}
