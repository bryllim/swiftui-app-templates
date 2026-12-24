import simd

/// A material worked out at one point.
struct Surface {
    var albedo: V3
    var normal: V3
    var rough: Float
    /// Reflection straight on.
    var shine: V3
    /// How far a brushed surface smears reflections along the outline.
    var smear: Float = 0
    /// Soft glow at grazing angles, from fibres standing up.
    var fuzz: V3 = .zero
    /// How far light wraps round the edge of shade, for wax and paper.
    var wrap: Float = 0
    /// How much of a lamp's light this spot lets through, for weaves and fibres.
    var thread: Float = 1
}

extension Material {
    /// `pixel` is the size of a pixel in centimetres. Texture finer than that fades out instead of sparkling.
    func surface(_ v: Vertex, pixel: Float) -> Surface {
        let p = v.local
        @inline(__always) func fade(_ cycles: Float) -> Float { clamp01(1.5 - cycles * pixel * 2.4) }
        /// Tilts the normal by a bump whose height is `height`.
        func bumped(_ amount: Float, _ step: Float, _ height: (V3) -> Float) -> V3 {
            guard amount > 0.0005 else { return v.normal }
            let here = height(p)
            let across = V3(height(p + V3(step, 0, 0)) - here, height(p + V3(0, step, 0)) - here, height(p + V3(0, 0, step)) - here) * (amount / step)
            return unit(v.normal - (across - v.normal * simd_dot(across, v.normal)))
        }
        let dielectric = V3(repeating: 0.04)

        switch kind {
        case .stoneware:
            let sandy = fade(9), cloud = Noise.fractal(p * 0.45, octaves: 2)
            var albedo = colour * (1 + 0.10 * cloud + 0.09 * sandy * Noise.value(p * 9))
            let patch = smooth(-0.5, 0.6, Noise.value(p * 0.8 + 70))
            let iron = smooth(0.66, 0.92, Noise.value(p * 6.1 + 40)) * fade(5) * 0.7 * patch + smooth(0.52, 0.8, Noise.value(p * 14 + 9)) * fade(12) * 0.42
            albedo = mix(albedo, second, iron)
            let rings = sinf(v.uv.x * 5.2 + 1.4 * Noise.value(V3(v.uv.x * 0.7, 3, 0)) + Noise.value(p * 0.35) * 0.9)
            let tilt = 0.028 * rings * fade(1)
            var normal = bumped(0.012 * sandy, 0.03) { Noise.value($0 * 14) + 0.5 * Noise.value($0 * 27) }
            normal = unit(normal + simd_cross(v.grain, v.normal) * tilt)
            return Surface(albedo: albedo, normal: normal, rough: rough, shine: dielectric * 0.8)

        case .glaze:
            var bead: Float = 0, bared: Surface?, covered: Float = 1
            if let foot {
                let line = foot.height + 0.14 * Noise.value(V3(p.x * 0.55, 1, p.z * 0.55)) + 0.02 * Noise.value(p * 2.5)
                let above = p.y - line
                if above < pixel {
                    var clay = Material(.stoneware, foot.clay, foot.clay * 0.45, rough: 0.66)
                    clay.foot = nil
                    bared = clay.surface(v, pixel: pixel)
                    covered = clamp01(above / pixel * 0.5 + 0.5)
                    if covered == 0, let bared { return bared }
                }
                // It runs down and stops in a thick lip.
                bead = expf(-max(above, 0) * 5)
            }
            // Thin on edges, deep in hollows.
            let depth = clamp01(0.5 + bead * 0.5 - v.bend * 0.085 + 0.16 * Noise.fractal(p * V3(0.5, 0.22, 0.5), octaves: 2))
            let thin = smooth(0.42, 0.0, depth)
            var albedo = colour * (1.12 - 0.34 * depth)
            albedo = mix(albedo, second, thin * 0.85)
            let speck = smooth(0.70, 0.82, Noise.spots(p * 5.5 + 20)) * fade(6) * 0.35
            albedo = mix(albedo, second * 0.7, speck)
            // A hand-thrown wall is never quite true, and a gloss shows it.
            let wander = V3(Noise.value(p * 0.42), Noise.value(p * 0.42 + 31), Noise.value(p * 0.42 + 57)) * 0.022
                + simd_cross(v.grain, v.normal) * (0.010 * sinf(v.uv.x * 3.1 + Noise.value(p * 0.3) * 2) - bead * 0.45)
            var coat = Surface(albedo: albedo, normal: unit(v.normal + wander), rough: rough, shine: dielectric * 1.15)
            if let bared {
                coat.albedo = mix(bared.albedo, coat.albedo, covered)
                coat.normal = unit(mix(bared.normal, coat.normal, covered))
                coat.rough = mix(bared.rough, coat.rough, covered)
            }
            return coat

        case .enamel:
            let peel = V3(Noise.value(p * 2.2), Noise.value(p * 2.2 + 31), Noise.value(p * 2.2 + 57)) * 0.006 * fade(3)
            return Surface(albedo: colour, normal: unit(v.normal + peel), rough: rough, shine: dielectric)

        case .brushed:
            // Fine lines run round the piece, so they change along the outline only.
            let along = v.uv.x
            let drift = Noise.value(p * 0.8) * 0.02
            let fine = Noise.value(V3(along * 46, 1 + drift, 0)) * fade(46) + Noise.value(V3(along * 17, 9, v.uv.y * 0.05)) * 0.8 * fade(17)
            let normal = unit(v.normal + simd_cross(v.grain, v.normal) * (fine * 0.035))
            return Surface(albedo: .zero, normal: normal, rough: rough, shine: colour * (1 + 0.07 * fine), smear: 0.34)

        case .polished:
            return Surface(albedo: .zero, normal: v.normal, rough: rough, shine: colour)

        case .glass:
            return Surface(albedo: .zero, normal: v.normal, rough: 0, shine: dielectric * 1.1)

        case .wood:
            return wood(p, v, fade: fade)

        case .linen:
            let threads: Float = 7.5 / scale
            let slub = Noise.value(V3(p.y * 1.7, 5, v.uv.y * 0.3)) * 0.5
            let a = v.uv.y * threads, b = v.uv.x * threads + slub * 0.25
            let visible = fade(threads * 1.1)
            let (wa, wb) = (a - a.rounded(.down), b - b.rounded(.down))
            let over = (Int(a.rounded(.down)) &+ Int(b.rounded(.down))) & 1 == 0
            let ridge = over ? sinf(wa * .pi) * (0.55 + 0.45 * sinf(wb * .pi)) : sinf(wb * .pi) * (0.55 + 0.45 * sinf(wa * .pi))
            let thick = Noise.value(V3(a.rounded(.down) * 0.71, 2, p.y * 0.5)) * 0.5 + Noise.value(V3(b.rounded(.down) * 0.83, 7, v.uv.y * 0.4)) * 0.5
            var albedo = mix(colour, second, over ? 0.12 : 0.5) * (1 + 0.16 * thick)
            albedo *= mix(0.93, 0.62 + 0.46 * ridge, visible)
            let slope = V2(over ? cosf(wa * .pi) : 0, over ? 0 : cosf(wb * .pi)) * (0.34 * visible)
            let normal = unit(v.normal - v.grain * slope.x - simd_cross(v.grain, v.normal) * slope.y)
            return Surface(albedo: albedo, normal: normal, rough: 0.9, shine: dielectric * 0.5, fuzz: colour * 0.10, wrap: 0.18, thread: mix(0.8, 0.86 + 0.2 * ridge, visible) * (1 + 0.12 * thick))

        case .wool:
            let q = V3(v.uv.x * 6, v.uv.y * 1.2, p.y * 2)
            let nap = Noise.fractal(q, octaves: 2) * fade(6), curl = Noise.value(p * 15) * fade(15)
            var albedo = colour * (1 + 0.22 * nap + 0.14 * curl)
            // Two stripes near each selvedge.
            let end = abs(p.y) + 0.05 * curl
            let stripe = max(smooth(10.9, 11.0, end) - smooth(11.9, 12.0, end), smooth(12.6, 12.7, end) - smooth(13.0, 13.1, end))
            albedo = mix(albedo, second * (1 + 0.2 * nap), stripe)
            return Surface(albedo: albedo, normal: bumped(0.05 * fade(8), 0.04) { Noise.value($0 * 8) + 0.6 * Noise.value($0 * 17) },
                           rough: 1, shine: dielectric * 0.3, fuzz: colour * 0.55 + V3(repeating: 0.03), wrap: 0.25)

        case .paper:
            let fibre = Noise.value(V3(v.uv.y * 1.1, p.y * 5, 4)) * 0.6 * fade(5) + Noise.value(p * 0.5) * 0.4
            return Surface(albedo: colour * (glow > 0 ? 0.55 : 1) * (1 + 0.07 * fibre), normal: bumped(0.006 * fade(6), 0.05) { Noise.value($0 * 4) }, rough: 0.8, shine: dielectric * 0.5, wrap: 0.35)

        case .wax:
            return Surface(albedo: colour * (1 + 0.03 * Noise.value(p * 1.3)), normal: bumped(0.008, 0.05) { Noise.value($0 * 2.2) }, rough: rough, shine: dielectric, wrap: 0.45)

        case .bristle:
            let strand = Noise.value(V3(v.uv.y * 9 * scale, v.uv.x * 0.35, 2)) * fade(9) + 0.7 * Noise.value(V3(v.uv.y * 4 * scale, v.uv.x * 0.2, 8))
            let albedo = mix(second, colour, clamp01(0.55 + 0.6 * strand))
            return Surface(albedo: albedo, normal: unit(v.normal + v.grain * (0.5 * strand)), rough: 0.55, shine: dielectric * 0.9)

        case .cork:
            let grain = Noise.fractal(p * 6, octaves: 3)
            let albedo = mix(colour, second, smooth(0.08, 0.34, grain) * 0.75) * (1 + 0.15 * Noise.value(p * 2.1))
            return Surface(albedo: albedo, normal: bumped(0.05 * fade(6), 0.04) { Noise.fractal($0 * 6, octaves: 2) }, rough: 0.9, shine: dielectric * 0.4)

        case .sand:
            let grain = Noise.value(p * 26) * fade(26)
            return Surface(albedo: mix(colour, second, clamp01(0.4 + 0.5 * grain)), normal: bumped(0.03 * fade(20), 0.02) { Noise.value($0 * 24) }, rough: 0.9, shine: dielectric * 0.5)

        case .leather:
            let pores = Noise.value(p * 12) * fade(12)
            return Surface(albedo: colour * (1 + 0.12 * Noise.fractal(p * 1.2, octaves: 2) + 0.08 * pores), normal: bumped(0.012 * fade(12), 0.03) { Noise.value($0 * 12) },
                           rough: rough, shine: dielectric)
        }
    }

    /// Growth rings cut wherever the lathe happened to go through them, with fibres and pores along the grain.
    private func wood(_ p: V3, _ v: Vertex, fade: (Float) -> Float) -> Surface {
        // Turn the grain's direction into y.
        let side = unit(simd_cross(axis, abs(axis.x) < 0.8 ? V3(1, 0, 0) : V3(0, 0, 1))), front = simd_cross(side, axis)
        let q = V3(simd_dot(p, side), simd_dot(p, axis), simd_dot(p, front)) / scale
        let sway = V2(Noise.value(V3(q.x * 0.22, q.y * 0.09, 1)), Noise.value(V3(3, q.y * 0.09, q.z * 0.22))) * 0.5
        // The heart of the tree is outside the piece, off to one side.
        let from = V2(q.x + 3.1 + sway.x, q.z + 5.3 + sway.y)
        let ring = (from.x * from.x + from.y * from.y).squareRoot() * 3.6 + 0.4 * Noise.value(V3(q.x * 0.6, q.y * 0.2, q.z * 0.6))
        let index = ring.rounded(.down), t = ring - index
        // Slow darkening through the year, then a sharp start to the next.
        let late = t * t * (0.75 + 0.5 * Noise.cell(Int(index), 4)) * (1 - smooth(0.93, 1.0, t))
        let fibre = Noise.value(V3(q.x * 13, q.y * 0.5, q.z * 13)) * fade(13) + 0.6 * Noise.value(V3(q.x * 5, q.y * 0.22, q.z * 5))
        let pore = smooth(0.42, 0.75, Noise.value(V3(q.x * 19, q.y * 0.9, q.z * 19))) * fade(15) * (0.35 + 0.65 * (1 - t))
        var albedo = mix(colour, second, clamp01(late * 0.46 + 0.15 * fibre + 0.08))
        albedo = mix(albedo, second * 0.55, pore * 0.5)
        albedo *= 1 + 0.10 * Noise.value(q * V3(0.35, 0.07, 0.35))
        let normal = unit(v.normal + (side * Noise.value(V3(q.x * 13, q.y * 0.5, q.z * 13 + 7)) + front * fibre) * (0.022 * fade(13)))
        return Surface(albedo: albedo, normal: normal, rough: rough + 0.12 * late, shine: V3(repeating: 0.036))
    }
}
