import simd

/// Smooth value noise in three dimensions, about -1 to 1. Cheap enough to call many times a pixel.
enum Noise {
    @inline(__always) private static func hash(_ x: Int32, _ y: Int32, _ z: Int32) -> Float {
        var h = UInt32(bitPattern: x &* 374_761_393 &+ y &* 668_265_263 &+ z &* 1_274_126_177)
        h = (h ^ (h >> 13)) &* 1_274_126_177
        h ^= h >> 16
        return Float(h & 0xFFFF) * (2 / 65_535) - 1
    }

    @inline(__always) static func value(_ p: V3) -> Float {
        let cell = p.rounded(.down)
        let f = p - cell
        let u = f * f * f * (f * (f * 6 - 15) + 10)
        let x = Int32(cell.x), y = Int32(cell.y), z = Int32(cell.z)
        let near = SIMD4<Float>(hash(x, y, z), hash(x, y &+ 1, z), hash(x, y, z &+ 1), hash(x, y &+ 1, z &+ 1))
        let far = SIMD4<Float>(hash(x &+ 1, y, z), hash(x &+ 1, y &+ 1, z), hash(x &+ 1, y, z &+ 1), hash(x &+ 1, y &+ 1, z &+ 1))
        let across = near + (far - near) * u.x
        let a = across.x + (across.y - across.x) * u.y
        let b = across.z + (across.w - across.z) * u.y
        return a + (b - a) * u.z
    }

    static func fractal(_ p: V3, octaves: Int) -> Float {
        var sum: Float = 0, gain: Float = 0.5, q = p
        for _ in 0..<octaves {
            sum += value(q) * gain
            gain *= 0.5
            q = q * 2.03 + V3(7.1, 3.7, 5.3)
        }
        return sum
    }

    /// Small round spots, -1 to 1. Two lattices at odd angles hide the square grid that shows when one is cut off high.
    static func spots(_ p: V3) -> Float {
        let a = V3(0.62 * p.x + 0.55 * p.y - 0.56 * p.z, -0.36 * p.x + 0.83 * p.y + 0.42 * p.z, 0.70 * p.x - 0.06 * p.y + 0.71 * p.z)
        return 0.62 * (value(a) + value(V3(a.z, a.x, a.y) * 0.93 + 11.3))
    }

    /// One random number for a whole cell, 0 to 1.
    @inline(__always) static func cell(_ x: Int, _ y: Int, _ z: Int = 0) -> Float {
        hash(Int32(truncatingIfNeeded: x), Int32(truncatingIfNeeded: y), Int32(truncatingIfNeeded: z)) * 0.5 + 0.5
    }
}
