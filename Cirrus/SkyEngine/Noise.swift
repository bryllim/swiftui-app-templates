import simd

/// The noises a cloud is made of. All are pure functions of position, so any part of a cloud can be
/// worked out on any thread.
enum Noise {
    @inline(__always)
    static func hash(_ x: Int32, _ y: Int32, _ z: Int32, _ seed: UInt32) -> UInt32 {
        var h = UInt32(bitPattern: x) &* 0x8da6_b343 ^ UInt32(bitPattern: y) &* 0xd816_3841
        h ^= UInt32(bitPattern: z) &* 0xcb1a_b31f ^ seed &* 0x9e37_79b9
        h = (h ^ (h >> 15)) &* 0x2c1b_3c6d
        h = (h ^ (h >> 12)) &* 0x297a_2d39
        return h ^ (h >> 15)
    }

    @inline(__always) static func unit(_ h: UInt32) -> Float { Float(h & 0xffff) * (1 / 65535) }

    /// Smooth value noise, 0...1, averaging 0.5.
    @inline(__always)
    static func value(_ p: SIMD3<Float>, _ seed: UInt32) -> Float {
        let f0 = p.rounded(.down)
        let i = SIMD3<Int32>(truncatingIfNeeded: SIMD3<Int32>(f0))
        let f = p - f0
        let u = f * f * f * (f * (f * 6 - 15) + 10)
        @inline(__always) func c(_ x: Int32, _ y: Int32, _ z: Int32) -> Float {
            unit(hash(i.x &+ x, i.y &+ y, i.z &+ z, seed))
        }
        let a = mix(c(0, 0, 0), c(1, 0, 0), t: u.x), b = mix(c(0, 1, 0), c(1, 1, 0), t: u.x)
        let d = mix(c(0, 0, 1), c(1, 0, 1), t: u.x), e = mix(c(0, 1, 1), c(1, 1, 1), t: u.x)
        return mix(mix(a, b, t: u.y), mix(d, e, t: u.y), t: u.z)
    }

    /// Value noise in several octaves, -1...1.
    @inline(__always)
    static func drift(_ p: SIMD3<Float>, octaves: Int, _ seed: UInt32) -> Float {
        var q = p, sum: Float = 0, a: Float = 0.5, total: Float = 0
        for o in 0..<octaves {
            sum += (value(q, seed &+ UInt32(o)) * 2 - 1) * a
            total += a
            q = SIMD3(q.y * 1.93 + 3.1, q.z * 1.93 - q.x * 0.31 + 7.7, q.x * 1.93 + 1.3)
            a *= 0.5
        }
        return sum / total
    }

    /// Noise combed along x: every octave keeps the same grain, so it makes long threads. -1...1.
    @inline(__always)
    static func strands(_ p: SIMD3<Float>, octaves: Int, _ seed: UInt32) -> Float {
        var q = p, sum: Float = 0, a: Float = 0.5, total: Float = 0
        for o in 0..<octaves {
            sum += (value(q, seed &+ UInt32(o)) * 2 - 1) * a
            total += a
            q = q * SIMD3(1.45, 2.15, 1.6) + SIMD3(5.3, 2.9, 7.1)
            a *= 0.62
        }
        return sum / total
    }

    /// Round bumps with creases between them, 0...1: the surface of a cauliflower, and of a cumulus.
    /// Bumps grow outward from scattered points, so two neighbours meet in a sharp valley.
    @inline(__always)
    static func billow(_ p: SIMD3<Float>, _ seed: UInt32) -> Float {
        let f0 = p.rounded(.down)
        let i = SIMD3<Int32>(truncatingIfNeeded: SIMD3<Int32>(f0))
        let f = p - f0
        var nearest: Float = 9
        for z in Int32(-1)...1 {
            for y in Int32(-1)...1 {
                for x in Int32(-1)...1 {
                    let h = hash(i.x &+ x, i.y &+ y, i.z &+ z, seed)
                    let jitter = SIMD3(Float(h & 1023), Float((h >> 10) & 1023), Float((h >> 20) & 1023)) * (1 / 1023)
                    let d = SIMD3(Float(x), Float(y), Float(z)) + jitter - f
                    nearest = min(nearest, simd_length_squared(d))
                }
            }
        }
        return max(0, 1 - nearest)
    }

    @inline(__always) static func mix(_ a: Float, _ b: Float, t: Float) -> Float { a + (b - a) * t }

    @inline(__always)
    static func smooth(_ lo: Float, _ hi: Float, _ x: Float) -> Float {
        let t = min(max((x - lo) / (hi - lo), 0), 1)
        return t * t * (3 - 2 * t)
    }
}

/// A small repeatable random source, so a cloud is the same cloud every time it is made.
struct Dice {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x9e37_79b9_7f4a_7c15 | 1 }
    mutating func roll() -> Float {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return Float(state >> 40) / Float(1 << 24)
    }
    mutating func roll(_ lo: Float, _ hi: Float) -> Float { lo + (hi - lo) * roll() }
}
