import simd

extension Rig {
    /// The colour of a point on a ring: turned metal, the lines and figures cut into it, and shadow.
    @inline(__always) func colour(ring index: Int, _ hit: Hit, x: Float, y: Float, pixel: Float) -> V3 {
        let ring = rings.base + index
        let p = hit.at
        let radius = (p.x * p.x + p.y * p.y).squareRoot()
        let share = turnShare(p.y, p.x)

        // Light that does not depend on what is cut into the metal.
        let place = share * Float(Sheen.steps), step = Int(place), part = place - Float(step)
        let row = ring.pointee.sheen + hit.face.rawValue * (Sheen.steps + 1) + step
        let rest = row[0].rest + (row[1].rest - row[0].rest) * part
        let key = row[0].key + (row[1].key - row[0].key) * part
        let light = lit(ring.pointee.world(p), except: Int32(index))
        let sum = rest + key * light
        var colour = V3(sum.x, sum.y, sum.z)
        guard hit.face == .flat || hit.face == .outerWall else { return colour }

        // How far this pixel reaches along and across the ring, so that fine lines thin out instead of flickering.
        let d = ring.pointee.ray(x, y), size = pixel * hit.distance
        var stepX = V2(ring.pointee.right.x, ring.pointee.right.y) * size, stepY = V2(ring.pointee.up.x, ring.pointee.up.y) * size
        if hit.face == .flat {
            stepX -= V2(d.x, d.y) * (size * ring.pointee.right.z / d.z)
            stepY -= V2(d.x, d.y) * (size * ring.pointee.up.z / d.z)
        }
        let out = V2(p.x, p.y) / radius, along = V2(-out.y, out.x)
        let reachAlong = max(abs(simd_dot(along, stepX)), abs(simd_dot(along, stepY)))
        let reachOut = max(abs(simd_dot(out, stepX)), abs(simd_dot(out, stepY)))
        // Cut lines run from the top of the ring, clockwise as the ring faces the camera's side.
        let around = ring.pointee.side < 0 ? share - 0.25 : 0.25 - share
        let clock = around < 0 ? around + 1 : around
        let world = ring.pointee.turnX * along.x + ring.pointee.turnY * along.y
        let lean = simd_dot(world, Studio.key) * (ring.pointee.side < 0 ? 1 : -1)

        if hit.face == .outerWall {
            guard ring.pointee.count > 0 else { return colour }
            let depth = rise(ring.pointee.half * 0.55, ring.pointee.half * 0.35, abs(p.z))
            let line = cut(ring, clock, reachAlong / radius, width: 0.0024 / radius, every: 1)
            return mix(colour, colour * 0.42, line.cover * depth * 0.8)
        }

        // The filling of a line is chosen by the light alone. Chosen by the grain it would change along the line.
        let even = colour
        let width = ring.pointee.outer - ring.pointee.inner
        let marks = min((radius - ring.pointee.inner) / width, 1) * Float(Rig.latheSteps)
        colour *= mix(ring.pointee.turning[Int(marks)], 1, rise(0.01, 0.06, reachOut / width))
        // The face is dished by a hair, so the light also falls away across it, towards the lamp on one side of
        // the ring and away from it on the other.
        colour *= 1 + (marks / Float(Rig.latheSteps) - 0.5) * (out.x * ring.pointee.lamp.x + out.y * ring.pointee.lamp.y) * 0.62

        // Two turned grooves frame the scale.
        for groove in [ring.pointee.inner + ring.pointee.bevel + width * 0.055, ring.pointee.outer - ring.pointee.bevel - width * 0.055] {
            let line = lineCover(radius - groove, width: 0.0022, size: max(reachOut, 1e-4))
            let lip = lineCover(radius - groove - 0.0026, width: 0.0018, size: max(reachOut, 1e-4))
            colour *= 1 - line * 0.6 + lip * 0.35
        }
        guard ring.pointee.count > 0 else { return colour }
        return engraved(colour, on: even, ring, clock: clock, radius: radius, width: width, reachAlong: reachAlong / radius, reachOut: reachOut, lean: lean, light: light)
    }

    /// The graduations, the figures, and the coloured index.
    @inline(__always) private func engraved(_ metalColour: V3, on even: V3, _ ring: UnsafeMutablePointer<RingFrame>, clock: Float, radius: Float, width: Float,
                                            reachAlong: Float, reachOut: Float, lean: Float, light: Float) -> V3 {
        var colour = metalColour
        let edge = ring.pointee.outer - ring.pointee.bevel - width * 0.12
        let tone = ring.pointee.filled >= 1 ? 1 : 1 - rise(-0.0015, 0.0015, clock - ring.pointee.filled)
        let filling = Metal.filling(on: even) * ((0.5 + 0.5 * light) * self.light)
        // Lines not yet reached are cut but hardly filled.
        let paint = mix(mix(metalColour, filling, 0.26), filling, tone)
        let inward = edge - radius
        if inward > -reachOut, inward < width * 0.42 {
            let line = cut(ring, clock, reachAlong, width: 0.0044 / radius, every: 1)
            let long: Float = line.number % ring.pointee.long == 0 ? 0.34 : (line.number % ring.pointee.middle == 0 ? 0.25 : 0.17)
            let ends = lineCover(inward - width * long / 2, width: width * long, size: max(reachOut, 1e-4))
            // One wall of the cut faces the lamp and the other faces away.
            colour *= 1 + line.wall * lean * metal.cut * ends * light
            colour = mix(colour, paint, line.cover * ends)
        }
        if let strip = ring.pointee.strip, radius > ring.pointee.stripLow, radius < ring.pointee.stripHigh {
            let ink = read(strip, ring, clock, radius, reachAlong)
            colour *= 1 + ink.wall * lean * metal.cut * light
            colour = mix(colour, filling, ink.cover)
        }
        if ring.pointee.index >= 0 {
            var away = clock - ring.pointee.index
            away -= away.rounded()
            // A wedge set into the outer edge, pointing in.
            let depth = (ring.pointee.outer - ring.pointee.bevel - radius) / (width * 0.56)
            let half = 0.017 * max(1 - depth, 0) + 0.0016
            let cover = lineCover(away * 2 * .pi * radius, width: half * 2, size: max(reachAlong * radius, 1e-4)) * (depth > 0 && depth < 1 ? 1 : 0)
            colour = mix(colour, Metal.signal * (0.35 + 0.65 * light) * self.light, cover)
        }
        return colour
    }

    /// The nearest graduation, how much of the pixel it covers, and which of its walls is here.
    @inline(__always) private func cut(_ ring: UnsafeMutablePointer<RingFrame>, _ clock: Float, _ reach: Float, width: Float, every: Float)
        -> (cover: Float, wall: Float, number: Int32) {
        let count = ring.pointee.count, place = clock * count, nearest = place.rounded()
        let away = (place - nearest) / count
        let lineWidth = width / (2 * .pi), size = max(reach / (2 * .pi), 1e-6)
        let cover = lineCover(away, width: lineWidth, size: size)
        let wall = lineCover(away + lineWidth * 0.8, width: lineWidth * 0.6, size: size) - lineCover(away - lineWidth * 0.8, width: lineWidth * 0.6, size: size)
        // Where lines are closer than pixels they melt into an even tone.
        let blend = rise(0.35, 0.8, size * count)
        return (mix(cover, lineWidth * count, blend), wall * (1 - blend), Int32(nearest))
    }

    @inline(__always) private func read(_ strip: UnsafePointer<UInt8>, _ ring: UnsafeMutablePointer<RingFrame>, _ clock: Float, _ radius: Float, _ reach: Float)
        -> (cover: Float, wall: Float) {
        let width = Int(ring.pointee.stripWidth), height = Int(ring.pointee.stripHeight)
        let u = clock * Float(width) - 0.5
        let v = (ring.pointee.stripHigh - radius) / (ring.pointee.stripHigh - ring.pointee.stripLow) * Float(height) - 0.5
        guard v >= 0, v < Float(height - 1) else { return (0, 0) }
        let row = Int(v), fv = v - Float(row)
        @inline(__always) func at(_ u: Float) -> Float {
            let u = u < 0 ? u + Float(width) : (u >= Float(width) ? u - Float(width) : u)
            let column = Int(u), next = column + 1 == width ? 0 : column + 1, fu = u - Float(column)
            let top = Float(strip[row * width + column]) * (1 - fu) + Float(strip[row * width + next]) * fu
            let low = Float(strip[(row + 1) * width + column]) * (1 - fu) + Float(strip[(row + 1) * width + next]) * fu
            return (top + (low - top) * fv) / 255
        }
        // Squeezed letters need more than one look along the ring.
        let spread = max(reach / (2 * .pi) * Float(width), 1.6), a = at(u - spread / 4), b = at(u + spread / 4)
        return ((a + b) / 2, b - a)
    }

    /// The colour of a pin: polished steel, small and plain.
    @inline(__always) func colour(pin hit: Hit) -> V3 {
        let view = simd_normalize(V3(0, 0, Self.distance) - hit.at)
        let entry = Sheen.entry(hit.normal, across: .zero, spread: 0, view: view, isPolished: true, studio: studio, metal: metal, light: light)
        let sum = entry.rest + entry.key * lit(hit.at, except: -1)
        return V3(sum.x, sum.y, sum.z) * 1.1
    }
}
