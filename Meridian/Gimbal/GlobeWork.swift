import simd

/// A leg of the route, ready to be measured against.
struct Arc {
    var from: V3, to: V3
    /// Square to the plane the arc lies in, and the two edges it runs between.
    var pole: V3, start: V3, end: V3
    var isNext: Bool

    init?(_ leg: Globe.Leg) {
        let cross = simd_cross(leg.from, leg.to)
        guard simd_length(cross) > 1e-4 else { return nil }
        (from, to, isNext) = (leg.from, leg.to, leg.isNext)
        pole = simd_normalize(cross)
        start = simd_cross(pole, leg.from)
        end = simd_cross(leg.to, pole)
    }
}

extension Rig {
    /// The colour of the globe where a ray met it: dark glass, a line for every hour of longitude, the side
    /// of the Earth that has the sun, and the route.
    @inline(__always) func colour(globe hit: Hit, _ globe: Globe, arcs: Bench<Arc>, pixel: Float) -> V3 {
        let n = hit.normal
        let p = V3(simd_dot(n, globeTurn.columns.0), simd_dot(n, globeTurn.columns.1), simd_dot(n, globeTurn.columns.2))
        let view = simd_normalize(V3(0, 0, Self.distance) - hit.at)
        let facing = max(simd_dot(n, view), 0.02)
        let shadow = lit(hit.at, except: Hit.globe)

        // The sun has set for good about six degrees past the edge of day.
        let height = simd_dot(p, globe.sun)
        let day = rise(-0.105, 0.03, height)
        let key = max(simd_dot(n, Studio.key), 0)
        let isBare = studio.isBare
        let night: Float = isBare ? 0.006 : 0.0022, noon: Float = isBare ? 0.03 : 0.021
        let soft = 0.3 + 0.7 * key * shadow
        var colour = V3(0.9, 0.96, 1.08) * (mix(night, noon, day) * soft)

        // How far across the globe one pixel reaches, in radians.
        let reach = pixel * hit.distance / globe.radius
        if globe.hasGrid { colour += V3(0.92, 0.97, 1.05) * (grid(p, n, reach: reach) * mix(0.022, isBare ? 0.3 : 0.24, day) * (0.4 + 0.6 * soft)) }
        // The edge of day itself, as fine as the grid.
        let edge = lineCover(height, width: 0.008, size: reach / facing.squareRoot())
        colour += V3(repeating: edge * 0.05)

        // Glass over all of it. It shows the lamp, the room, and the rings around it.
        let seen = 2 * simd_dot(n, view) * n - view
        let fresnel = 0.035 + 0.75 * pow(1 - facing, 5)
        var mirrored = studio.room(seen)
        let lamp = studio.lamp(seen) * shadow * (isBare ? 1.3 : 0.7)
        mirrored += V3(repeating: lamp)
        let ring = reflection(from: hit.at, toward: seen)
        mirrored = mix(mirrored, ring.colour * (isBare ? 0.6 : 1), ring.cover)
        colour += mirrored * (fresnel * light)
        colour *= mix(0.35, 1, light)

        return route(colour, p, globe, arcs, reach: reach / max(facing.squareRoot(), 0.4))
    }

    /// Lines every fifteen degrees, which is one hour of the Earth's turn, and every fifteen of latitude.
    @inline(__always) private func grid(_ p: V3, _ n: V3, reach: Float) -> Float {
        let level = max((1 - p.z * p.z).squareRoot(), 0.02)
        // East and north at this point, in the camera's directions, give the rate each coordinate changes across the picture.
        let east = globeTurn.columns.0 * (-p.y / level) + globeTurn.columns.1 * (p.x / level)
        let north = simd_cross(n, east)
        let nz = max(n.z, 0.05)
        @inline(__always) func rate(_ v: V3) -> Float {
            let gx = v.x - v.z * n.x / nz, gy = v.y - v.z * n.y / nz
            return (gx * gx + gy * gy).squareRoot()
        }
        let longitude = turnShare(p.y, p.x) * 24, latitude = asin(min(max(p.z, -1), 1)) / (.pi / 12)
        let sizeEast = reach * rate(east) / level * (12 / .pi), sizeNorth = reach * rate(north) * (12 / .pi)
        let acrossEast = longitude - longitude.rounded(), acrossNorth = latitude - latitude.rounded()
        let hour = Int(longitude.rounded()) % 24, band = Int(latitude.rounded())
        // Lines keep one width on screen, thin out where they crowd, and most stop short of the poles.
        let isPrime = hour == 0 || hour == 12
        let crowd = 1 - rise(0.12, 0.45, sizeEast)
        let polar: Float = hour % 6 == 0 ? 1 : 1 - rise(4.9, 5, abs(latitude))
        let meridian = lineCover(acrossEast, width: sizeEast * 1.25, size: sizeEast) * crowd * polar * (isPrime ? 1.5 : 0.85)
        let parallel = abs(band) < 6 ? lineCover(acrossNorth, width: sizeNorth * 1.25, size: sizeNorth) * (1 - rise(0.12, 0.45, sizeNorth)) * (band == 0 ? 1.6 : 0.85) : 0
        return max(meridian, parallel)
    }

    /// A ring as the globe's glass sees it: only its overall tone, which is all that survives in so faint a mirror.
    @inline(__always) private func reflection(from point: V3, toward: V3) -> (cover: Float, colour: V3) {
        for index in stride(from: rings.count - 1, through: 0, by: -1) {
            let ring = rings.base + index
            let from = ring.pointee.local(point), d = ring.pointee.local(toward)
            guard abs(d.z) > 1e-3 else { continue }
            let t = -from.z / d.z
            guard t > 0.01 else { continue }
            let x = from.x + t * d.x, y = from.y + t * d.y, radius = (x * x + y * y).squareRoot()
            let cover = rise(ring.pointee.inner - 0.012, ring.pointee.inner + 0.012, radius) * (1 - rise(ring.pointee.outer - 0.012, ring.pointee.outer + 0.012, radius))
            guard cover > 0.01 else { continue }
            let step = Int(turnShare(y, x) * Float(Sheen.steps))
            // The side the camera sees is the only one worked out. The other is near enough.
            let entry = ring.pointee.sheen[step]
            let sum = (entry.rest + entry.key) * 1.6
            return (cover, V3(sum.x, sum.y, sum.z))
        }
        return (0, .zero)
    }

    @inline(__always) private func route(_ ground: V3, _ p: V3, _ globe: Globe, _ arcs: Bench<Arc>, reach: Float) -> V3 {
        var colour = ground
        for index in 0..<arcs.count {
            let arc = arcs.base + index
            let tint = arc.pointee.isNext ? Metal.signal : V3(0.9, 0.93, 0.98), aura = arc.pointee.isNext ? Metal.signalGlow : V3(0.8, 0.85, 0.95)
            let strength = (arc.pointee.isNext ? 1 : 0.42) * globe.glow
            let isWithin = simd_dot(p, arc.pointee.start) > 0 && simd_dot(p, arc.pointee.end) > 0
            let toFrom = simd_length(p - arc.pointee.from), toTo = simd_length(p - arc.pointee.to), ends = min(toFrom, toTo)
            let away = isWithin ? abs(simd_dot(p, arc.pointee.pole)) : ends
            guard away < 0.4 else { continue }
            let width: Float = max(arc.pointee.isNext ? 0.017 : 0.011, reach * 1.2)
            let line = isWithin ? lineCover(away, width: width, size: reach) : 0
            // Each place is a dot in a clear ring.
            let dot = lineCover(ends, width: width * 3.1, size: reach)
            let clear = lineCover(ends, width: width * 5.6, size: reach)
            colour = mix(colour, colour * 0.25, clear * strength)
            let glow = exp(-away * 26) * 0.34 + exp(-away * 9) * 0.1
            colour += aura * (glow * strength * (arc.pointee.isNext ? 1 : 0.35))
            let core = max(line * (1 - clear), dot)
            colour = mix(colour, tint, core * strength)
        }
        if let here = globe.here {
            let away = simd_length(p - here)
            colour += V3(1, 0.86, 0.6) * (exp(-away * 22) * 0.5 * globe.glow)
            colour = mix(colour, V3(repeating: 3), lineCover(away, width: max(0.062, reach * 4), size: reach) * globe.glow)
        }
        return colour
    }
}
