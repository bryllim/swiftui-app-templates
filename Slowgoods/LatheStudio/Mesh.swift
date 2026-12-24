import simd

struct Vertex {
    var at: V3
    var normal: V3
    /// The way the lathe or the brush ran.
    var grain: V3
    /// Where this was in the part before it was leaned and moved. Textures are fixed to this.
    var local: V3
    /// Centimetres along the outline, and round it at its widest.
    var uv: V2
    var bend: Float
}

/// Every part as triangles, with a coarser set of the same vertices for working out shadows.
struct Mesh {
    var vertices: [Vertex] = []
    var triangles: [SIMD3<UInt32>] = []
    var coarse: [SIMD3<UInt32>] = []
    /// The same for glass, which shades the table but not what stands behind it.
    var coarseGlass: [SIMD3<UInt32>] = []
    /// Which part each triangle belongs to.
    var owner: [UInt8] = []

    init(_ parts: [Part], detail: Float) {
        for (index, part) in parts.enumerated() {
            switch part.shape {
            case .turned(let profile, let pull): turn(profile, pull, part, UInt8(index), detail)
            case .rod(let beads, let flatness): bend(beads, flatness, part, UInt8(index), detail)
            }
        }
    }

    private static func place(_ part: Part) -> (V3) -> V3 {
        let (sx, cx, sz, cz) = (sinf(part.lean.x), cosf(part.lean.x), sinf(part.lean.y), cosf(part.lean.y))
        return { v in
            let a = V3(v.x, v.y * cx - v.z * sx, v.y * sx + v.z * cx)
            return V3(a.x * cz - a.y * sz, a.x * sz + a.y * cz, a.z)
        }
    }

    private mutating func turn(_ profile: Profile, _ pull: Part.Pull?, _ part: Part, _ owner: UInt8, _ detail: Float) {
        let widest = profile.knots.map(\.at.x).max() ?? 1
        let samples = profile.samples(spacing: detail)
        // Divisible by four so the coarse mesh closes up.
        let girth = (2 * .pi * widest * 4).rounded() / 4
        let around = max(Int((girth / detail / 4).rounded(.up)) * 4, 48)
        let place = Self.place(part)
        let start = vertices.count
        for sample in samples {
            for step in 0...around {
                // Starts at the back, so any seam in a texture is out of sight.
                let angle = Float(step) / Float(around) * 2 * .pi + .pi
                let (s, c) = (sinf(angle), cosf(angle))
                let radius = pull?(angle, sample.at.y, sample.at.x) ?? sample.at.x
                let local = V3(radius * s, sample.at.y, radius * c)
                let normal = V3(sample.normal.x * s, sample.normal.y, sample.normal.x * c)
                vertices.append(Vertex(at: local, normal: normal, grain: V3(c, 0, -s), local: local,
                                       uv: V2(sample.along, Float(step) / Float(around) * girth), bend: sample.bend))
            }
        }
        if pull != nil { reface(start, rows: samples.count, columns: around + 1) }
        for i in start..<vertices.count {
            vertices[i].at = place(vertices[i].at) + part.move
            vertices[i].normal = place(vertices[i].normal)
            vertices[i].grain = place(vertices[i].grain)
        }
        stitch(start, rows: samples.count, columns: around + 1, owner, isGlass: part.material.kind == .glass)
    }

    private mutating func bend(_ beads: [Part.Bead], _ flatness: Float, _ part: Part, _ owner: UInt8, _ detail: Float) {
        let line = Spline.through(beads.map { SIMD4($0.at, $0.radius) }, steps: 24)
        let widest = beads.map(\.radius).max() ?? 0.1
        let girth = 2 * .pi * widest
        let around = max(Int((girth / detail / 4).rounded(.up)) * 4, 24)
        var rows: [(at: V3, along: V3, radius: Float, slope: Float, travelled: Float)] = []
        var travelled: Float = 0
        func direction(_ i: Int) -> V3 {
            let (a, b) = (line[max(i - 1, 0)], line[min(i + 1, line.count - 1)])
            return unit(V3(b.x - a.x, b.y - a.y, b.z - a.z))
        }
        // Rounded ends.
        func cap(_ i: Int, _ sign: Float) -> [(at: V3, along: V3, radius: Float, slope: Float, travelled: Float)] {
            let p = line[i], d = direction(i)
            return (0...6).map { step in
                let a = Float(step) / 6 * .pi / 2
                return (V3(p.x, p.y, p.z) + d * (sign * p.w * cosf(a) * 0.6), d, max(p.w * sinf(a), 0.0005), sign * cosf(a), travelled)
            }
        }
        rows += cap(0, -1).dropLast()
        for i in line.indices {
            let p = line[i]
            if i > 0 { travelled += simd_distance(V3(p.x, p.y, p.z), V3(line[i - 1].x, line[i - 1].y, line[i - 1].z)) }
            rows.append((V3(p.x, p.y, p.z), direction(i), p.w, 0, travelled))
        }
        rows += cap(line.count - 1, 1).reversed().dropFirst()

        let place = Self.place(part)
        let start = vertices.count
        var side = unit(simd_cross(rows[0].along, abs(rows[0].along.z) < 0.9 ? V3(0, 0, 1) : V3(1, 0, 0)))
        for row in rows {
            // Carry the side vector along so the rod does not twist.
            side = unit(side - row.along * simd_dot(side, row.along))
            let up = simd_cross(row.along, side)
            for step in 0...around {
                let angle = Float(step) / Float(around) * 2 * .pi
                let (s, c) = (sinf(angle), cosf(angle))
                let offset = side * (c * row.radius * flatness) + up * (s * row.radius)
                let across = unit(side * (c / flatness) + up * s)
                let normal = unit(across * (1 - row.slope * row.slope).squareRoot() + row.along * row.slope)
                vertices.append(Vertex(at: place(row.at + offset) + part.move, normal: place(normal), grain: place(simd_cross(row.along, across)),
                                       local: V3(c * row.radius, row.travelled, s * row.radius),
                                       uv: V2(row.travelled, Float(step) / Float(around) * girth), bend: 0))
            }
        }
        stitch(start, rows: rows.count, columns: around + 1, owner, isGlass: part.material.kind == .glass)
    }

    /// Works the normals out from the neighbours, for shapes that have been pulled about.
    private mutating func reface(_ start: Int, rows: Int, columns: Int) {
        let old = vertices
        for row in 0..<rows {
            for column in 0..<columns {
                let left = column == 0 ? columns - 2 : column - 1, right = column == columns - 1 ? 1 : column + 1
                let across = old[start + row * columns + right].at - old[start + row * columns + left].at
                let up = old[start + min(row + 1, rows - 1) * columns + column].at - old[start + max(row - 1, 0) * columns + column].at
                let normal = simd_cross(across, up)
                let index = start + row * columns + column
                if simd_length_squared(normal) > 1e-10, old[index].local.x != 0 || old[index].local.z != 0 {
                    let faced = unit(normal)
                    vertices[index].normal = simd_dot(faced, old[index].normal) < 0 ? -faced : faced
                }
            }
        }
    }

    private mutating func stitch(_ start: Int, rows: Int, columns: Int, _ owner: UInt8, isGlass: Bool) {
        func grid(_ rowSteps: [Int], _ columnStep: Int, _ body: (SIMD3<UInt32>) -> Void) {
            for (row, next) in zip(rowSteps, rowSteps.dropFirst()) {
                for column in stride(from: 0, to: columns - 1, by: columnStep) {
                    let a = UInt32(start + row * columns + column), b = a + UInt32(columnStep)
                    let c = UInt32(start + next * columns + column), d = c + UInt32(columnStep)
                    body([a, b, c])
                    body([b, d, c])
                }
            }
        }
        grid(Array(0..<rows), 1) {
            triangles.append($0)
            self.owner.append(owner)
        }
        var steps = Array(stride(from: 0, to: rows, by: 3))
        if steps.last != rows - 1 { steps.append(rows - 1) }
        grid(steps, 4) { if isGlass { coarseGlass.append($0) } else { coarse.append($0) } }
    }
}
