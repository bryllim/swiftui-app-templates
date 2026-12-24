import Dispatch
import simd

/// A picture being made: colour already multiplied by coverage, as it will be on screen.
struct Plate {
    let width: Int
    let height: Int
    var pixels: [SIMD4<Float>]

    init(width: Int, height: Int) {
        (self.width, self.height) = (width, height)
        pixels = [SIMD4<Float>](repeating: .zero, count: width * height)
    }

    /// Reads between pixels, clear outside.
    func sample(_ x: Float, _ y: Float) -> SIMD4<Float> {
        guard x >= 0, y >= 0, x < Float(width - 1), y < Float(height - 1) else { return .zero }
        let column = Int(x), row = Int(y), at = row * width + column, fx = x - Float(column), fy = y - Float(row)
        return pixels.withUnsafeBufferPointer { p in
            let top = p[at] + (p[at + 1] - p[at]) * fx, low = p[at + width] + (p[at + width + 1] - p[at + width]) * fx
            return top + (low - top) * fy
        }
    }
}

/// Fills triangles with eight samples a pixel, then colours each pixel once per surface that shows in it.
struct Raster {
    typealias Eight = SIMD8<Float>

    /// Eight places inside a pixel, no two in the same row or column.
    private static let px = Eight(0.5625, 0.4375, 0.8125, 0.3125, 0.1875, 0.0625, 0.6875, 0.9375)
    private static let py = Eight(0.3125, 0.6875, 0.5625, 0.1875, 0.8125, 0.4375, 0.9375, 0.0625)
    private static let band = 24

    let mesh: Mesh
    let materials: [Material]
    let open: [V2]
    let shader: Shader
    let lens: Lens
    let turn: Turn
    /// Draws the object upside down under the table, for its reflection.
    let isMirrored: Bool
    /// How far down the reflection reaches, in centimetres.
    var depth: Float = 1

    private struct Corner { var at: V3, facing: Float }
    private struct Hit { var triangle: Int32 = -1, depth: Float = -.infinity }

    func draw(into plate: inout Plate) {
        let width = plate.width, height = plate.height
        let corners = mesh.vertices.map { vertex -> Corner in
            var p = turn.apply(vertex.at), n = turn.apply(vertex.normal)
            if isMirrored { (p.y, n.y) = (-p.y, -n.y) }
            return Corner(at: lens.project(p), facing: simd_dot(n, lens.eye - p))
        }
        let isGlass = materials.map { $0.kind == .glass }

        // Sort triangles into bands of rows, so each thread needs only its own small buffers.
        let bands = (height + Self.band - 1) / Self.band
        var bins = [[Int32]](repeating: [], count: bands)
        for (index, t) in mesh.triangles.enumerated() {
            let a = corners[Int(t.x)], b = corners[Int(t.y)], c = corners[Int(t.z)]
            if !isGlass[Int(mesh.owner[index])], a.facing < 0, b.facing < 0, c.facing < 0 { continue }
            if isMirrored, min(mesh.vertices[Int(t.x)].at.y, mesh.vertices[Int(t.y)].at.y) > depth * 4 { continue }
            let low = min(a.at.y, b.at.y, c.at.y), high = max(a.at.y, b.at.y, c.at.y)
            guard high > 0, low < Float(height), max(a.at.x, b.at.x, c.at.x) > 0, min(a.at.x, b.at.x, c.at.x) < Float(width) else { continue }
            for band in max(Int(low) / Self.band, 0)...min(Int(high) / Self.band, bands - 1) { bins[band].append(Int32(index)) }
        }
        let filled = bins
        plate.pixels.withUnsafeMutableBufferPointer { pixels in
            guard let base = pixels.baseAddress else { return }
            let output = Shared(base)
            corners.withUnsafeBufferPointer { corners in
                guard let first = corners.baseAddress else { return }
                let corners = Shared(UnsafeMutablePointer(mutating: first))
                DispatchQueue.concurrentPerform(iterations: bands) { band in
                    guard !filled[band].isEmpty else { return }
                    fill(filled[band], rows: band * Self.band..<min((band + 1) * Self.band, height), width: width, corners, isGlass, output)
                }
            }
        }
    }

    private func fill(_ triangles: [Int32], rows: Range<Int>, width: Int, _ corners: Shared<Corner>, _ isGlass: [Bool], _ output: Shared<SIMD4<Float>>) {
        let count = rows.count * width
        var nearest = [Eight](repeating: Eight(repeating: -.infinity), count: count)
        var owners = [SIMD8<Int32>](repeating: SIMD8(repeating: -1), count: count)
        var through: [Glass.Pixel] = []

        func cover(_ index: Int32, _ body: (_ at: Int, _ x: Int, _ y: Int, _ inside: SIMDMask<SIMD8<Int32>>, _ depth: Eight, _ facesUs: Bool) -> Void) {
            let t = mesh.triangles[Int(index)]
            let a = corners[Int(t.x)].at, b = corners[Int(t.y)].at, c = corners[Int(t.z)].at
            let area = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
            guard abs(area) > 1e-7 else { return }
            let inverse = 1 / area
            let x0 = max(Int(min(a.x, b.x, c.x)), 0), x1 = min(Int(max(a.x, b.x, c.x)), width - 1)
            let y0 = max(Int(min(a.y, b.y, c.y)), rows.lowerBound), y1 = min(Int(max(a.y, b.y, c.y)), rows.upperBound - 1)
            guard x0 <= x1, y0 <= y1 else { return }
            for y in y0...y1 {
                let sy = Self.py + Float(y)
                for x in x0...x1 {
                    let sx = Self.px + Float(x)
                    let w0 = ((b.x - sx) * (c.y - sy) - (b.y - sy) * (c.x - sx)) * inverse
                    let w1 = ((c.x - sx) * (a.y - sy) - (c.y - sy) * (a.x - sx)) * inverse
                    let w2 = 1 - w0 - w1
                    let inside = (w0 .>= -1e-5) .& (w1 .>= -1e-5) .& (w2 .>= -1e-5)
                    guard any(inside) else { continue }
                    let depth: Eight = w0 * a.z + w1 * b.z + w2 * c.z
                    // The picture's y runs down, so a triangle facing us winds the other way.
                    body((y - rows.lowerBound) * width + x, x, y, inside, depth, (area < 0) != isMirrored)
                }
            }
        }

        for index in triangles where !isGlass[Int(mesh.owner[Int(index)])] {
            cover(index) { at, _, _, inside, depth, _ in
                let wins = inside .& (depth .> nearest[at])
                guard any(wins) else { return }
                nearest[at].replace(with: depth, where: wins)
                owners[at].replace(with: SIMD8(repeating: index), where: wins)
            }
        }
        if isGlass.contains(true) {
            through = [Glass.Pixel](repeating: Glass.Pixel(), count: count)
            for index in triangles where isGlass[Int(mesh.owner[Int(index)])] {
                cover(index) { at, x, y, inside, depth, facesUs in
                    let part = Int(mesh.owner[Int(index)])
                    // Anything solid in front hides the glass; anything solid inside shortens it.
                    let solid = nearest[at]
                    let reach = depth.replacing(with: solid, where: solid .> depth)
                    through[at].thickness.replace(with: through[at].thickness + (facesUs ? reach : -reach), where: inside)
                    let seen = inside .& (depth .> solid)
                    var samples = 0
                    for i in 0..<8 where seen[i] { samples += 1 }
                    guard samples > 0 else { return }
                    through[at].tint = materials[part].colour
                    let vertex = point(index, Float(x) + 0.5, Float(y) + 0.5, corners)
                    let shine = shader.gleam(vertex.0, facesUs: facesUs)
                    through[at].shine += shine * (Float(samples) / 8 * (facesUs ? 1 : 0.55))
                    if facesUs {
                        // Averaged over the triangles in the pixel: along a rim there are several, and the steepest would sparkle.
                        let share = Float(samples) / 8
                        through[at].behind += shader.gathered(vertex.0) * share
                        through[at].edge += shader.steepness(vertex.0) * share
                        through[at].faces += share
                    }
                }
            }
        }

        for row in rows {
            for x in 0..<width {
                let at = (row - rows.lowerBound) * width + x
                var pixel = resolve(owners[at], x, row, corners)
                if !through.isEmpty, through[at].thickness.max() > 0 || through[at].shine != .zero {
                    pixel = through[at].over(pixel, studio: shader.tables.room.studio)
                }
                output[row * width + x] = pixel
            }
        }
    }

    /// Averages the samples, shading each different surface in the pixel once.
    private func resolve(_ owners: SIMD8<Int32>, _ x: Int, _ y: Int, _ corners: Shared<Corner>) -> SIMD4<Float> {
        guard owners.max() >= 0 else { return .zero }
        var sum = SIMD4<Float>.zero
        var left = owners
        // Neighbouring triangles of one smooth surface count as the same thing; two or three shades is plenty.
        for _ in 0..<3 {
            var first = -1
            for i in 0..<8 where left[i] >= 0 {
                first = i
                break
            }
            guard first >= 0 else { break }
            let leader = left[first], part = mesh.owner[Int(leader)], facing = mesh.vertices[Int(mesh.triangles[Int(leader)].x)].normal
            var weight: Float = 0, middle = V2.zero
            for i in 0..<8 where left[i] >= 0 {
                let other = Int(left[i])
                guard left[i] == leader || (mesh.owner[other] == part && simd_dot(mesh.vertices[Int(mesh.triangles[other].x)].normal, facing) > 0.9) else { continue }
                weight += 1
                middle += V2(Self.px[i], Self.py[i])
                left[i] = -1
            }
            middle /= weight
            let (vertex, light) = point(leader, Float(x) + middle.x, Float(y) + middle.y, corners)
            var share = weight / 8
            if isMirrored { share *= expf(-vertex.at.y / depth) }
            let colour = Shader.develop(shader.colour(vertex, materials[Int(part)], open: light, spread: spread(leader, corners)))
            sum += SIMD4(colour, 1) * share
        }
        return sum
    }

    /// How far a triangle's surface turns from one pixel to the next.
    private func spread(_ index: Int32, _ corners: Shared<Corner>) -> Float {
        let t = mesh.triangles[Int(index)], (i, j, k) = (Int(t.x), Int(t.y), Int(t.z))
        func along(_ a: Int, _ b: Int) -> Float {
            let step = corners[a].at - corners[b].at
            return simd_length_squared(mesh.vertices[a].normal - mesh.vertices[b].normal) / max(step.x * step.x + step.y * step.y, 0.01)
        }
        return min(max(along(i, j), along(j, k), along(k, i)).squareRoot(), 0.45)
    }

    /// The surface at a place in the picture, from the corners of its triangle.
    private func point(_ index: Int32, _ x: Float, _ y: Float, _ corners: Shared<Corner>) -> (Vertex, V2) {
        let t = mesh.triangles[Int(index)], (i, j, k) = (Int(t.x), Int(t.y), Int(t.z))
        let a = corners[i].at, b = corners[j].at, c = corners[k].at
        let inverse = 1 / ((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x))
        // Kept near the triangle: the samples may have come from its neighbour.
        let w0 = min(max(((b.x - x) * (c.y - y) - (b.y - y) * (c.x - x)) * inverse, -1), 2)
        let w1 = min(max(((c.x - x) * (a.y - y) - (c.y - y) * (a.x - x)) * inverse, -1), 2)
        let w2 = 1 - w0 - w1
        return mesh.vertices.withUnsafeBufferPointer { v in
            let (p, q, r) = (v[i], v[j], v[k])
            let vertex = Vertex(at: p.at * w0 + q.at * w1 + r.at * w2, normal: unit(p.normal * w0 + q.normal * w1 + r.normal * w2),
                                grain: unit(p.grain * w0 + q.grain * w1 + r.grain * w2), local: p.local * w0 + q.local * w1 + r.local * w2,
                                uv: p.uv * w0 + q.uv * w1 + r.uv * w2, bend: p.bend * w0 + q.bend * w1 + r.bend * w2)
            let light = open.withUnsafeBufferPointer { $0[i] * w0 + $0[j] * w1 + $0[k] * w2 }
            return (vertex, simd_clamp(light, V2.zero, V2(repeating: 1)))
        }
    }
}

/// Everything one pixel looks through: how much glass, and what glints off it.
enum Glass {
    struct Pixel {
        /// Near faces less far faces, in centimetres, for each sample.
        var thickness = SIMD8<Float>.zero
        var shine = V3.zero
        var tint = V3(repeating: 1)
        /// Light from the room bent towards us through the body of the glass.
        var behind = V3.zero
        /// Where the wall turns away it bends the black cards into view, which is what draws clear glass on white.
        var edge: Float = 0
        /// How many near faces went into those two.
        var faces: Float = 0

        /// Lays the glass over what is behind it. What passes through is kept as clear as its dullest
        /// colour allows, and the rest is added back, so the tint survives on a white or black page.
        func over(_ solidBehind: SIMD4<Float>, studio: Studio) -> SIMD4<Float> {
            let edge = edge / max(faces, 1), behind = behind / max(faces, 1)
            var passed = V3.zero
            for i in 0..<8 {
                // Light finds its way round the thickest parts, so they stay a deep colour and never go black.
                let depth = min(max(thickness[i], 0), 1.7)
                passed += V3(powf(tint.x, depth), powf(tint.y, depth), powf(tint.z, depth))
            }
            passed *= 1 - 0.7 * edge
            // As light on screen, not in the lens.
            passed = V3(powf(passed.x / 8, 1 / 2.2), powf(passed.y / 8, 1 / 2.2), powf(passed.z / 8, 1 / 2.2))
            let clear = min(passed.x, passed.y, passed.z)
            let page = studio == .gallery ? V3(repeating: 1) : simd_min(Shader.develop(behind * 0.55), V3(repeating: 0.5))
            let open = studio == .gallery ? (1 - solidBehind.w) * clear : 0
            var solid = V3(solidBehind.x, solidBehind.y, solidBehind.z) * passed + (studio == .gallery ? passed - V3(repeating: clear) : passed) * page * (1 - solidBehind.w)
            let alpha = 1 - (1 - solidBehind.w) * clear
            if studio == .night {
                // What the glass keeps back shows as its own colour, or smoke would be as black as the room and look like clear.
                let own = V3(powf(tint.x, 1 / 2.2), powf(tint.y, 1 / 2.2), powf(tint.z, 1 / 2.2))
                let body = own / max(own.x, own.y, own.z, 0.01), lit = Shader.develop(behind * 1.6) * 1.3 + V3(repeating: 0.13)
                solid += body * lit * ((1 - clear) * (1 - clear) * (1.15 - 0.75 * edge) * (1 - 0.6 * solidBehind.w))
            }
            // A glint adds to whatever light is already there, the page included, so the page goes in and comes out again.
            let whole = solid + V3(repeating: open)
            let lit = V3(powf(powf(whole.x, 2.2) + shine.x, 1 / 2.2), powf(powf(whole.y, 2.2) + shine.y, 1 / 2.2), powf(powf(whole.z, 2.2) + shine.z, 1 / 2.2))
            let colour = simd_max(simd_min(lit, V3(repeating: 1)) - V3(repeating: open), V3.zero)
            return SIMD4(colour, min(max(alpha, colour.x, colour.y, colour.z), 1))
        }
    }
}

extension Shader {
    /// Light glancing off one face of a sheet of glass.
    func gleam(_ v: Vertex, facesUs: Bool) -> V3 {
        let point = turn.apply(v.at), view = unit(eye - point)
        var n = turn.apply(v.normal)
        if !facesUs { n = -n }
        let facing = max(simd_dot(n, view), 0.02), edge = 1 - facing, edge2 = edge * edge
        // In the white room the rim shows the black cards instead of the walls.
        let rim = tables.room.studio == .gallery ? 0.12 : Float(0.75)
        return mirrored(n, view, point, blur: 0) * (0.045 + rim * edge2 * edge2 * edge)
    }

    /// 0 where a face looks at us, 1 where it is seen edge on.
    func steepness(_ v: Vertex) -> Float {
        let view = unit(eye - turn.apply(v.at))
        return smooth(0.45, 0.95, 1 - abs(simd_dot(turn.apply(v.normal), view)))
    }

    /// What the glass picks up from the room behind it.
    func gathered(_ v: Vertex) -> V3 {
        let point = turn.apply(v.at), view = unit(eye - point), n = turn.apply(v.normal)
        return tables.reflection(lights.undo(unit(-view - n * 0.55)), blur: 0.6) * 0.16
    }
}
