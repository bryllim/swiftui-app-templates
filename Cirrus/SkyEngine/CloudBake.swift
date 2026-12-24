import Foundation
import simd

/// Marches rays through a cloud and writes down how each light in `Lamp.keys` falls on it.
/// This is the slow part. It happens once for each cloud; after that the picture is put together from
/// these maps by arithmetic simple enough to do again on every frame.
struct CloudBake {
    /// Most places along one ray that are remembered. The rest of the ray is folded into them.
    static let kept = 20

    let volume: CloudVolume
    let form: CloudForm
    let width: Int
    let height: Int
    private let count: Store<UInt8>
    private let share: Store<Float>
    private let depth: Store<Float>
    private let alpha: Store<Float>

    init(form: CloudForm, volume: CloudVolume, width: Int) {
        self.form = form
        self.volume = volume
        self.width = width
        height = CloudPlate.height(for: width)
        let n = width * height
        count = Store(n, 0)
        share = Store(n * Self.kept, 0)
        depth = Store(n * Self.kept, 0)
        alpha = Store(n, 0)
        look()
    }

    /// A ray for one pixel: slightly spread, and looking up a little so the base can be seen.
    @inline(__always)
    private func ray(_ x: Int, _ y: Int) -> (from: SIMD3<Float>, along: SIMD3<Float>, at: SIMD2<Float>) {
        let px = ((Float(x) + 0.5) / Float(width) - 0.5) * CloudPlate.wide
        let py = (0.5 - (Float(y) + 0.5) / Float(height)) * CloudPlate.high
        let along = simd_normalize(SIMD3(px * 0.10, py * 0.10 + 0.13, -1))
        let back = CloudVolume.half.z / -along.z
        return (SIMD3(px, py, 0) - along * back, along, SIMD2(px, py))
    }

    private func look() {
        let grid = volume.grid, step = volume.cell * 0.6, kept = Self.kept, filled = volume.filled(), m = filled.size
        Parallel.rows(height) { y in
            for x in 0..<width {
                let i = y * width + x, r = ray(x, y)
                var through: Float = 1, held: Float = 0, heldAt: Float = 0, n = 0, t: Float = 0
                let far = CloudVolume.half.z * 2 / -r.along.z
                let start = (r.from - grid.origin) / grid.cell, stride = r.along / grid.cell
                while t < far, through > 0.008 {
                    let g = start + stride * t
                    let b = SIMD3<Int32>(simd_max(g, .zero) / 8)
                    if g.x < 0 || g.y < 0 || Int(b.x) >= m.x || Int(b.y) >= m.y || Int(b.z) >= m.z || filled.any.at[(Int(b.z) * m.y + Int(b.y)) * m.x + Int(b.x)] == 0 {
                        // Three cubes at a time is still short of the next block's far side.
                        t += step * 5
                        continue
                    }
                    let d = grid.at(g)
                    if d > 0.02 {
                        let stop = 1 - exp(-d * step)
                        let gain = through * stop
                        held += gain
                        heldAt += gain * t
                        through -= gain
                        if held > 0.055, n < kept - 1 {
                            share.at[i * kept + n] = held
                            depth.at[i * kept + n] = heldAt / held
                            n += 1; held = 0; heldAt = 0
                        }
                    }
                    t += step
                }
                if held > 0 {
                    share.at[i * kept + n] = held
                    depth.at[i * kept + n] = heldAt / held
                    n += 1
                }
                count.at[i] = UInt8(n)
                alpha.at[i] = through <= 0.008 ? 1 : 1 - through
            }
        }
    }

    // MARK: Shadow

    /// How much cloud stands between each cube and a light, found by walking away from the light one slice at a time.
    private func shadow(_ light: SIMD3<Float>) -> Grid {
        let n = volume.size, out = Store<Float>(n.x * n.y * n.z, 0), dim = volume.dim, walk = ShadowWalk(light: light, size: n, cell: volume.cell)
        let (su, sv, nu, nv, iu, iv, run) = (walk.su, walk.sv, walk.nu, walk.nv, walk.iu, walk.iv, walk.run)
        let w00 = (1 - walk.fu) * (1 - walk.fv), w10 = walk.fu * (1 - walk.fv), w01 = (1 - walk.fu) * walk.fv, w11 = walk.fu * walk.fv
        for k in 1..<walk.slices {
            let (here, there) = walk.offsets(k)
            Parallel.runs(nv, of: 24) { rows in
                for b in rows {
                    let b0 = min(max(b + iv, 0), nv - 1) * sv, b1 = min(max(b + iv + 1, 0), nv - 1) * sv
                    for a in 0..<nu {
                        let a0 = min(max(a + iu, 0), nu - 1) * su, a1 = min(max(a + iu + 1, 0), nu - 1) * su
                        let p00 = there + b0 + a0, p10 = there + b0 + a1, p01 = there + b1 + a0, p11 = there + b1 + a1
                        let past = out.at[p00] * w00 + out.at[p10] * w10 + out.at[p01] * w01 + out.at[p11] * w11
                        let dense = dim.at[p00] * w00 + dim.at[p10] * w10 + dim.at[p01] * w01 + dim.at[p11] * w11
                        let i = here + b * sv + a * su
                        out.at[i] = past + (dense + dim.at[i]) * 0.5 * run
                    }
                }
            }
        }
        return Grid(size: n, cell: volume.cell, origin: volume.grid.origin, values: out)
    }

    // MARK: Light

    /// Where the soft light of the sky comes from, and that thrown back up from the ground, each as a few lights and their shares.
    static let sky: [(from: SIMD3<Float>, share: Float)] = [([0, 1, 0], 1), ([0.7, 0.7, 0.3], 0.7), ([-0.7, 0.7, 0.3], 0.7), ([0, 0.5, 0.9], 0.9)]
    static let ground: [(from: SIMD3<Float>, share: Float)] = [([0, -1, 0], 1), ([0.2, -0.3, 1], 0.6)]

    /// Light left after some depth of cloud. One bounce fades fast; light that has bounced many times wanders much
    /// further in, which is why the shaded side of a cloud is grey and not black.
    @inline(__always)
    static func seep(_ depth: Float) -> Float {
        0.44 * exp(-depth * 0.42) + 0.40 * exp(-depth * 0.10) + 0.16 * exp(-depth * 0.022)
    }

    /// The map for one light. `rim` lights thin cloud near the light itself.
    func sun(_ lamp: Lamp) -> [UInt8] {
        let shade = shadow(lamp.direction), nudge = lamp.direction * 0.9, place = lamp.place, kept = Self.kept
        let rim = lamp.rim
        return map { i, at, r in
            let away = simd_distance(at, place)
            let flare = rim * (1.4 / (1 + away * away * 7) + 0.35 / (1 + away * away * 1.2))
            var sum: Float = 0, total: Float = 0
            let start = (r.from - shade.origin) / shade.cell, stride = r.along / shade.cell
            for k in 0..<Int(count.at[i]) {
                let w = share.at[i * kept + k]
                // Read a cube nearer the light: the cube itself would shade its own face in a woven pattern.
                let d = shade.at(start + stride * depth.at[i * kept + k] + nudge)
                sum += w * (Self.seep(d) + flare * exp(-d * 0.9))
                total += w
            }
            return total > 0 ? sum / total : 0
        }
    }

    /// Light from a wide patch of sky or ground: several soft lights added together.
    func patch(_ lights: [(from: SIMD3<Float>, share: Float)]) -> [UInt8] {
        let shades = lights.map { (shadow(simd_normalize($0.0)), $0.1) }, kept = Self.kept
        let all = lights.reduce(0) { $0 + $1.1 }
        return map { i, _, r in
            var sum: Float = 0, total: Float = 0
            for k in 0..<Int(count.at[i]) {
                let w = share.at[i * kept + k], p = r.from + r.along * depth.at[i * kept + k]
                for (shade, part) in shades { sum += w * part * (0.75 * exp(-shade.look(p) * 0.16) + 0.25 * exp(-shade.look(p) * 0.03)) }
                total += w * all
            }
            return total > 0 ? sum / total : 0
        }
    }

    /// Lightning: light from a few points inside, dimmed by the cloud it has to cross to reach the surface.
    func glow() -> [UInt8] {
        guard !form.sparks.isEmpty else { return [] }
        let grid = volume.grid, kept = Self.kept, steps = 14
        return map { i, _, r in
            var sum: Float = 0, total: Float = 0
            for k in 0..<Int(count.at[i]) {
                let w = share.at[i * kept + k], p = r.from + r.along * depth.at[i * kept + k]
                for spark in form.sparks {
                    let path = SIMD3(spark.x, spark.y, spark.z) - p, far = simd_length(path)
                    var thick: Float = 0
                    for s in 0..<steps { thick += grid.look(p + path * ((Float(s) + 0.5) / Float(steps))) }
                    thick *= far / Float(steps)
                    sum += w * spark.w * exp(-thick * 0.055) / (1 + far * far * 7)
                }
                total += w
            }
            return total > 0 ? min(sum / total * 2.2, 2) : 0
        }
    }

    func opacity() -> [UInt8] {
        (0..<width * height).map { UInt8(min(max(alpha.at[$0], 0), 1) * 255 + 0.5) }
    }

    private func map(_ body: @Sendable (Int, SIMD2<Float>, (from: SIMD3<Float>, along: SIMD3<Float>, at: SIMD2<Float>)) -> Float) -> [UInt8] {
        let out = Store<UInt8>(width * height, 0)
        Parallel.rows(height) { y in
            for x in 0..<width where count.at[y * width + x] > 0 {
                let i = y * width + x, r = ray(x, y)
                out.at[i] = CloudPlate.pack(body(i, r.at, r))
            }
        }
        return Array(UnsafeBufferPointer(start: out.at, count: out.count))
    }
}

/// How shadow is walked through a block of cubes: one slice at a time away from the light, each looking back into the
/// slice before it, a little to the side.
struct ShadowWalk {
    let su, sv, nu, nv, iu, iv, slices: Int
    let fu, fv, run: Float
    private let sm: Int
    private let isDown: Bool

    init(light l: SIMD3<Float>, size n: SIMD3<Int>, cell: Float) {
        let strides = [1, n.x, n.x * n.y], main = (0..<3).max { abs(l[$0]) < abs(l[$1]) } ?? 1
        let others = (0..<3).filter { $0 != main }, u = others[0], v = others[1]
        let du = l[u] / abs(l[main]), dv = l[v] / abs(l[main])
        (su, sv, sm) = (strides[u], strides[v], strides[main])
        (nu, nv, slices) = (n[u], n[v], n[main])
        (iu, iv) = (Int(du.rounded(.down)), Int(dv.rounded(.down)))
        (fu, fv) = (du - du.rounded(.down), dv - dv.rounded(.down))
        run = cell / abs(l[main])
        isDown = l[main] > 0
    }

    /// Where slice `k` starts, and the one before it.
    func offsets(_ k: Int) -> (here: Int, there: Int) {
        let slice = isDown ? slices - 1 - k : k
        return (slice * sm, (isDown ? slice + 1 : slice - 1) * sm)
    }
}
