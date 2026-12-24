import simd

/// A cloud as a block of small cubes, each holding how much the cloud there dims light passing through it.
struct CloudVolume {
    static let half = SIMD3<Float>(1.5, 0.84, 0.70)
    let size: SIMD3<Int>
    let cell: Float
    let dim: Store<Float>

    static func size(_ cell: Float) -> SIMD3<Int> { SIMD3(Int(half.x * 2 / cell), Int(half.y * 2 / cell), Int(half.z * 2 / cell)) }

    init(form: CloudForm, cell: Float, evolved: Float = 0) {
        self.cell = cell
        let n = Self.size(cell)
        size = n
        let dim = Store<Float>(n.x * n.y * n.z, 0)
        self.dim = dim
        let rough = Self.skeleton(form, n, cell), origin = -Self.half + SIMD3(repeating: cell / 2)
        let b = form.bumps, reach = (b.x + b.y + b.z + b.w) * 0.65 + form.edge + form.bend * 0.7 + 0.05
        let change = SIMD3<Float>(0.35, -0.5, 0.25) * evolved, slow = Self.slow(form, rough, change, reach)
        Parallel.rows(n.z) { z in
            for y in 0..<n.y {
                for x in 0..<n.x {
                    let p = origin + SIMD3(Float(x), Float(y), Float(z)) * cell
                    let near = rough.look(p)
                    if near > reach { continue }
                    // Deep inside nothing can be seen, so nothing needs working out.
                    if near < -reach, form.torn == 0, p.y > form.base + form.baseSoft + 0.18, Self.half.z - abs(p.z) > 0.12 {
                        dim.at[(z * n.y + y) * n.x + x] = form.density
                        continue
                    }
                    let q = p * form.stretch
                    let broad = slow.look(p, rough), w = SIMD3(broad.x, broad.y, broad.z), boil = broad.w
                    let bent = p + w * form.bend
                    let far = rough.look(bent)
                    if far > (b.x + b.y + b.z + b.w) * 0.65 + 0.12 { continue }
                    let above = Noise.smooth(form.base, form.base + 0.22, p.y)
                    // Bumps are strong on the sunny, rising top and flatten out towards the base.
                    let lively = (0.45 + 0.55 * above) * (0.85 + 0.6 * w.x)
                    var d = far
                    let s = q * form.bumpScale + w * 0.36
                    d -= b.x * lively * (Noise.billow(s + change, form.seed &+ 21) - 0.35)
                    if d < b.y + b.z + b.w, d > -0.25 {
                        d -= b.y * lively * (Noise.billow(s * 2.17 + 4.7 + change * 1.6, form.seed &+ 31) - 0.35)
                        // The far side is only ever seen as a shadow, so it goes without the finest bumps.
                        if d < b.z + b.w, d > -0.16, p.z > -0.34 {
                            d -= b.z * lively * (0.5 + 0.6 * boil) * (Noise.billow(s * 4.6 + 1.9 + change * 2.4, form.seed &+ 41) - 0.35)
                            d -= b.w * (0.35 + 0.8 * boil) * (Noise.billow(s * 9.7 + 8.3 + change * 3, form.seed &+ 51) - 0.35)
                        }
                    }
                    // No real cloud is equally sharp all the way round: parts of it are always drying out.
                    let misty = form.mist * Noise.smooth(0.05, 0.5, Noise.drift(q * 2.6 + 31, octaves: 2, form.seed &+ 71))
                    // Vapour is never perfectly round.
                    d -= 0.055 * Noise.drift(q * 6.5 + w + change, octaves: 4, form.seed &+ 101) * lively
                    let edge = Noise.mix(form.edgeBelow, form.edge, t: above) + misty * 0.12
                    var body = Noise.smooth(0, edge, -d)
                    if body < 1 {
                        // Fine threads: they eat into the skin, and where the cloud is drying they trail off it.
                        let shred = Noise.drift(q * SIMD3(9, 12, 9) + w * 1.5 + change * 2, octaves: 5, form.seed &+ 81)
                        let skin = (0.30 + misty * 0.8) * min(body * 6, 1)
                        let trail = (0.05 + misty) * exp(-max(d, 0) / 0.035) * 0.55 * Noise.smooth(0.12, 0.55, shred)
                        body = min(max(body + (shred * skin + trail) * (1 - body), 0), 1)
                    }
                    // The base is where rising air starts to condense: flat overall, frayed close up.
                    let low = p.y - form.base
                    if low < form.baseSoft + 0.25 {
                        let fray = Noise.drift(q * SIMD3(7, 4, 7) + w, octaves: 5, form.seed &+ 91)
                        body *= Noise.smooth(-form.baseSoft, form.baseSoft, low + w.y * 0.05 + fray * 0.11)
                    }
                    if form.torn > 0 {
                        // The wind bends the threads, more at one end than the other, like hair over a shoulder.
                        let swept = SIMD3(q.x * 2.2, (q.y + w.y * 0.10 - p.x * p.x * 0.16) * 11, q.z * 3)
                        let thread = Noise.strands(swept, octaves: 6, form.seed &+ 61)
                        let patch = Noise.smooth(-0.35, 0.35, Noise.drift(q * SIMD3(1.6, 1.6, 1) + 3, octaves: 2, form.seed &+ 67))
                        body *= Noise.mix(1, pow(Noise.smooth(-0.30, 0.62, thread), 1.7) * (0.25 + 1.1 * patch), t: form.torn)
                    }
                    // Fades at the walls of the block, so a layer never shows a cut end.
                    body *= Noise.smooth(cell, 0.12, Self.half.z - abs(p.z)) * Noise.smooth(cell, 0.10, Self.half.y - abs(p.y))
                    dim.at[(z * n.y + y) * n.x + x] = body * form.density
                }
            }
        }
    }

    /// The slow noises, also on the coarse grid: three that bend the cloud, and one that says which faces boil.
    /// Some faces boil and others are smooth, since evenly spread bumps would look like popcorn.
    private static func slow(_ form: CloudForm, _ rough: Grid, _ change: SIMD3<Float>, _ reach: Float) -> Broad {
        let m = rough.size, out = Broad(values: Store(m.x * m.y * m.z, .zero))
        Parallel.rows(m.z) { z in
            for i in z * m.y * m.x..<(z + 1) * m.y * m.x where rough.values.at[i] < reach + rough.cell * 2 {
                let x = i % m.x, y = i / m.x % m.y
                let q = (rough.origin + SIMD3(Float(x), Float(y), Float(z)) * rough.cell) * form.stretch
                out.values.at[i] = SIMD4(Noise.drift(q * 1.7 + change, octaves: 3, form.seed), Noise.drift(q * 1.7 + 9.1 + change, octaves: 3, form.seed &+ 9),
                                         Noise.drift(q * 1.7 - 5.3, octaves: 2, form.seed &+ 17),
                                         Noise.smooth(-0.45, 0.35, Noise.drift(q * 2.9 - 13, octaves: 2, form.seed &+ 13)))
            }
        }
        return out
    }

    /// Four numbers at once on the skeleton's lattice.
    private struct Broad: Sendable {
        let values: Store<SIMD4<Float>>

        @inline(__always)
        func look(_ p: SIMD3<Float>, _ lattice: Grid) -> SIMD4<Float> {
            let n = lattice.size
            let g = simd_clamp((p - lattice.origin) / lattice.cell, .zero, SIMD3(Float(n.x) - 1.001, Float(n.y) - 1.001, Float(n.z) - 1.001))
            let i = SIMD3<Int32>(g), f = g - SIMD3<Float>(i), row = n.x, slab = n.x * n.y
            let v = values.at + (Int(i.z) * slab + Int(i.y) * row + Int(i.x))
            let a = simd_mix(v[0], v[1], SIMD4(repeating: f.x)), b = simd_mix(v[row], v[row + 1], SIMD4(repeating: f.x))
            let c = simd_mix(v[slab], v[slab + 1], SIMD4(repeating: f.x)), d = simd_mix(v[slab + row], v[slab + row + 1], SIMD4(repeating: f.x))
            return simd_mix(simd_mix(a, b, SIMD4(repeating: f.y)), simd_mix(c, d, SIMD4(repeating: f.y)), SIMD4(repeating: f.z))
        }
    }

    /// The skeleton on a grid four times coarser: it is smooth, so nothing is lost.
    private static func skeleton(_ form: CloudForm, _ n: SIMD3<Int>, _ cell: Float) -> Grid {
        let step = cell * 4
        let m = SIMD3(n.x / 4 + 3, n.y / 4 + 3, n.z / 4 + 3)
        let grid = Grid(size: m, cell: step, origin: -half - SIMD3(repeating: step / 2), values: Store<Float>(m.x * m.y * m.z, 0))
        Parallel.rows(m.z) { z in
            for y in 0..<m.y {
                for x in 0..<m.x {
                    grid.values.at[(z * m.y + y) * m.x + x] = form.skeleton(grid.origin + SIMD3(Float(x), Float(y), Float(z)) * step)
                }
            }
        }
        return grid
    }

    /// Which blocks of eight cubes hold any cloud, so rays can jump over the empty ones.
    func filled() -> (size: SIMD3<Int>, any: Store<UInt8>) {
        let m = (size &+ 7) / 8, any = Store<UInt8>(m.x * m.y * m.z, 0), n = size, dim = dim
        Parallel.rows(m.z) { bz in
            // One cube of overlap, because reading between points looks at the next one too.
            for z in max(bz * 8 - 1, 0)..<min(bz * 8 + 9, n.z) {
                for y in 0..<n.y {
                    for x in 0..<n.x where dim.at[(z * n.y + y) * n.x + x] > 0.02 {
                        for by in max(y - 1, 0) / 8...min((y + 1) / 8, m.y - 1) {
                            for bx in max(x - 1, 0) / 8...min((x + 1) / 8, m.x - 1) { any.at[(bz * m.y + by) * m.x + bx] = 1 }
                        }
                    }
                }
            }
        }
        return (m, any)
    }

    var grid: Grid { Grid(size: size, cell: cell, origin: -Self.half + SIMD3(repeating: cell / 2), values: dim) }
}

/// Numbers on a regular lattice, read smoothly between the points.
struct Grid: Sendable {
    let size: SIMD3<Int>
    let cell: Float
    let origin: SIMD3<Float>
    let values: Store<Float>

    @inline(__always)
    func look(_ p: SIMD3<Float>) -> Float {
        let g = (p - origin) / cell
        return at(g)
    }

    /// `g` is in cells from the first point. Outside the lattice the nearest edge is used.
    @inline(__always)
    func at(_ g: SIMD3<Float>) -> Float {
        let hi = SIMD3(Float(size.x) - 1.001, Float(size.y) - 1.001, Float(size.z) - 1.001)
        let c = simd_clamp(g, .zero, hi)
        let i = SIMD3<Int32>(c), f = c - SIMD3<Float>(i)
        let row = size.x, slab = size.x * size.y
        let p = values.at + (Int(i.z) * slab + Int(i.y) * row + Int(i.x))
        let near = SIMD4(p[0], p[row], p[slab], p[slab + row])
        let next = SIMD4(p[1], p[row + 1], p[slab + 1], p[slab + row + 1])
        let a = near + (next - near) * f.x
        let b = a.lowHalf * SIMD2(1 - f.y, f.y), d = a.highHalf * SIMD2(1 - f.y, f.y)
        return (b.x + b.y) * (1 - f.z) + (d.x + d.y) * f.z
    }
}
