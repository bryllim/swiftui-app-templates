import simd

/// The faces of a ring's section. Near means the side of the ring turned towards the camera.
enum Face: Int, CaseIterable {
    case flat, outerWall, innerWall, outerBevel, innerBevel, farOuterBevel, farInnerBevel
}

/// What one ring looks like all the way round, worked out before any pixel is drawn.
///
/// Every point of a face at the same angle has the same surface direction, so its light can be looked up by
/// angle instead of being worked out again for each of several hundred thousand pixels. Metal turned on a
/// lathe spreads a reflection across its grooves and hardly at all along them, which is what draws the bright
/// fans on a flat ring, so each entry looks at the room in several directions fanned across the grooves.
struct Sheen {
    static let steps = 360
    /// Room light in `rest`, lamp light in `key`, so that a shadow can take away only the second.
    struct Entry { var rest: V4, key: V4 }

    static func table(ring: Ring, turn: simd_float3x3, side: Float, eye: V3, studio: Studio, metal: Metal, light: Float) -> [Entry] {
        var table: [Entry] = []
        table.reserveCapacity(Face.allCases.count * (steps + 1))
        let half: Float = 0.7071068
        for face in Face.allCases {
            for step in 0...steps {
                let angle = Float(step) / Float(steps) * 2 * .pi
                let out = V3(cos(angle), sin(angle), 0), up = V3(0, 0, side)
                let normal: V3, across: V3, spread: Float
                switch face {
                case .flat: (normal, across, spread) = (up, out, 0.2)
                case .outerWall: (normal, across, spread) = (out, up, 0.16)
                case .innerWall: (normal, across, spread) = (-out, up, 0.16)
                case .outerBevel: (normal, across, spread) = ((out + up) * half, (out - up) * half, 0.05)
                case .innerBevel: (normal, across, spread) = ((up - out) * half, (out + up) * half, 0.05)
                case .farOuterBevel: (normal, across, spread) = ((out - up) * half, (out + up) * half, 0.05)
                case .farInnerBevel: (normal, across, spread) = ((-out - up) * half, (out - up) * half, 0.05)
                }
                let radius = face == .flat ? (ring.outer + ring.inner) / 2 : (face == .innerWall || face == .innerBevel || face == .farInnerBevel ? ring.inner : ring.outer)
                let view = simd_normalize(eye - turn * (out * radius))
                var entry = entry(turn * normal, across: turn * across, spread: spread, view: view, isPolished: spread < 0.1,
                                  isTurned: face == .flat, studio: studio, metal: metal, light: light)
                // The inside of a ring looks at the rest of the instrument, which is darker than the room.
                if face == .innerWall { (entry.rest, entry.key) = (entry.rest * metal.inside, entry.key * metal.inside) }
                table.append(entry)
            }
        }
        return table
    }

    static func entry(_ n: V3, across: V3, spread: Float, view: V3, isPolished: Bool, isTurned: Bool = false, studio: Studio, metal: Metal, light: Float) -> Entry {
        let reach = isPolished ? 1 : 4
        var room = V3.zero, lamp: Float = 0, total: Float = 0
        for k in -reach...reach {
            let share = Float(k) / Float(reach)
            let leaning = simd_normalize(n + across * (share * spread * 2.2))
            let weight = exp(-share * share * 2.4)
            let seen = 2 * simd_dot(leaning, view) * leaning - view
            room += studio.room(seen) * weight
            lamp += studio.lamp(seen) * weight
            total += weight
        }
        room /= total
        lamp /= total
        // Light at a glancing angle skims off the surface instead of entering it.
        let graze = pow(1 - clamp01(simd_dot(n, view)), 5)
        let tint = isPolished ? metal.cutEdge : metal.tint
        let skim = mix(tint, V3(repeating: 1), graze * metal.film)
        let sky = 0.35 + 0.65 * (n.y * 0.5 + 0.5)
        var rest = skim * room + metal.dull * sky * metal.ambient
        var key = skim * lamp + metal.dull * (max(simd_dot(n, Studio.key), 0) * 2.4)
        if isTurned {
            let band = band(n, out: across, view)
            rest *= mix(metal.shade, 1.12, band)
            key = (key * mix(metal.shade * 0.4, 1, band)) + metal.fan * band
            // However the ring stands, its face stays below the edges and the route.
            key = key / (1 + simd_reduce_max(key) / metal.most)
        } else if !isPolished {
            let along = simd_cross(n, across)
            key += metal.fan * fan(n, across, along, view, Studio.key)
            rest += metal.fan * V3(0.86, 0.95, 1.12) * (fan(n, across, along, view, Studio.strip) * 0.3)
        }
        return Entry(rest: V4(rest * light, 0), key: V4(key * light, 0))
    }

    /// The broad band a lamp draws over a turned face, 0 to 1: brightest where the grooves run square to the
    /// light, falling away round the ring to either side, and stronger on the side nearer the lamp.
    ///
    /// Worked out strictly, a ring that faces half way between the lamp and the eye would shine all the way
    /// round at once and look like a flat grey washer. A real lamp is close and never does that. So the band
    /// has a direction of its own that leans to the lamp, and it is never allowed to open up completely.
    private static func band(_ n: V3, out: V3, _ view: V3) -> Float {
        let lamp = Studio.key * 1.7 + view * 0.5
        var axis = lamp - n * simd_dot(lamp, n)
        let length = simd_length(axis)
        axis = length > 1e-4 ? axis / length : out
        let open = min(max(length, 0.62), 1.1), beside = simd_dot(axis, simd_cross(n, out)) * open, toward = simd_dot(axis, out)
        let streak = exp(-beside * beside / 0.085)
        return (streak * 0.82 + 0.18 * (0.5 + 0.5 * toward)) * (0.74 + 0.26 * toward)
    }

    /// The streak a small lamp draws across turned metal: long over the grooves, narrow along them.
    private static func fan(_ n: V3, _ across: V3, _ along: V3, _ view: V3, _ lamp: V3) -> Float {
        let middle = simd_normalize(view + lamp), up = simd_dot(middle, n)
        guard up > 0.02, simd_dot(n, lamp) > 0 else { return 0 }
        let a = simd_dot(middle, along) / up, b = simd_dot(middle, across) / up
        // Square on to the lamp there is no streak, only an even brightness, and less of it.
        let slant = (a * a + b * b).squareRoot()
        return exp(-a * a / 0.03 - b * b / 0.95) * mix(0.3, 1, rise(0.05, 0.5, slant)) * rise(0, 0.25, simd_dot(n, lamp))
    }
}
