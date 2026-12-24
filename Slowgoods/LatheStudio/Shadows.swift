import Dispatch
import simd

/// The object seen flat from the direction of a light. Anything further away than this picture is in shadow.
private struct DepthMap {
    static let side = 160
    let toward: V3, right: V3, up: V3, middle: V3
    let scale: Float
    private(set) var depths: [Float]

    init(toward: V3, middle: V3, radius: Float, vertices: [Vertex], triangles: [SIMD3<UInt32>]) {
        self.toward = toward
        self.middle = middle
        right = unit(simd_cross(abs(toward.y) < 0.95 ? V3(0, 1, 0) : V3(1, 0, 0), toward))
        up = simd_cross(toward, right)
        scale = Float(Self.side - 4) / (2 * radius)
        depths = [Float](repeating: -.infinity, count: Self.side * Self.side)
        let half = Float(Self.side) / 2
        let basis = (right, up, toward), scale = scale, side = Self.side
        depths.withUnsafeMutableBufferPointer { map in
            vertices.withUnsafeBufferPointer { vertices in
                @inline(__always) func flat(_ i: UInt32) -> V3 {
                    let p = vertices[Int(i)].at - middle
                    return V3(simd_dot(p, basis.0) * scale + half, simd_dot(p, basis.1) * scale + half, simd_dot(p, basis.2))
                }
                for t in triangles {
                    let a = flat(t.x), b = flat(t.y), c = flat(t.z)
                    let area = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
                    guard abs(area) > 1e-6 else { continue }
                    let x0 = max(Int(min(a.x, b.x, c.x)), 0), x1 = min(Int(max(a.x, b.x, c.x)) + 1, side - 1)
                    let y0 = max(Int(min(a.y, b.y, c.y)), 0), y1 = min(Int(max(a.y, b.y, c.y)) + 1, side - 1)
                    guard x0 <= x1, y0 <= y1 else { continue }
                    let inverse = 1 / area
                    for y in y0...y1 {
                        for x in x0...x1 {
                            let px = Float(x) + 0.5, py = Float(y) + 0.5
                            let w0 = ((b.x - px) * (c.y - py) - (b.y - py) * (c.x - px)) * inverse
                            let w1 = ((c.x - px) * (a.y - py) - (c.y - py) * (a.x - px)) * inverse
                            let w2 = 1 - w0 - w1
                            guard w0 >= -0.01, w1 >= -0.01, w2 >= -0.01 else { continue }
                            let depth = a.z * w0 + b.z * w1 + c.z * w2
                            if depth > map[y * side + x] { map[y * side + x] = depth }
                        }
                    }
                }
            }
        }
    }

    /// 1 in the light, 0 in shadow.
    @inline(__always) func isLit(_ point: V3, bias: Float) -> Bool {
        let p = point - middle, half = Float(Self.side) / 2
        let x = Int(simd_dot(p, right) * scale + half), y = Int(simd_dot(p, up) * scale + half)
        guard x >= 0, y >= 0, x < Self.side, y < Self.side else { return true }
        return depths.withUnsafeBufferPointer { $0[y * Self.side + x] } <= simd_dot(p, toward) + bias
    }

    /// The same, softened over the four nearest cells.
    @inline(__always) func lit(_ point: V3, bias: Float) -> Float {
        let p = point - middle, half = Float(Self.side) / 2
        let x = simd_dot(p, right) * scale + half - 0.5, y = simd_dot(p, up) * scale + half - 0.5
        guard x >= 0, y >= 0, x < Float(Self.side - 1), y < Float(Self.side - 1) else { return 1 }
        let column = Int(x), row = Int(y), fx = x - Float(column), fy = y - Float(row), depth = simd_dot(p, toward) + bias
        return depths.withUnsafeBufferPointer { map in
            @inline(__always) func cell(_ i: Int) -> Float { map[i] <= depth ? 1 : 0 }
            let at = row * Self.side + column
            return mix(mix(cell(at), cell(at + 1), fx), mix(cell(at + Self.side), cell(at + Self.side + 1), fx), fy)
        }
    }
}

/// The patch of table under the object, as a grid of values between lit and shaded.
struct Ground {
    static let side = 120
    let reach: Float
    var key: [Float]
    var rest: [Float]

    static func point(_ index: Int, reach: Float) -> V3 {
        let step = 2 * reach / Float(side - 1)
        return V3(Float(index % side) * step - reach, 0, Float(index / side) * step - reach)
    }

    /// The sky is only so many directions, which leaves faint overlapping shapes. Away from the object, where
    /// a shadow should be soft anyway, they are smoothed together.
    mutating func soften() {
        let side = Self.side, weights = (-7...7).map { expf(-Float($0 * $0) / 22) }
        func blurred(_ values: [Float], _ step: Int) -> [Float] {
            var result = values
            for y in 0..<side {
                for x in 0..<side {
                    var sum: Float = 0, total: Float = 0
                    for offset in -7...7 {
                        let (a, b) = (step == 1 ? x + offset : x, step == 1 ? y : y + offset)
                        guard a >= 0, b >= 0, a < side, b < side else { continue }
                        let weight = weights[offset + 7]
                        sum += values[b * side + a] * weight
                        total += weight
                    }
                    result[y * side + x] = sum / total
                }
            }
            return result
        }
        let soft = blurred(blurred(blurred(blurred(rest, 1), side), 1), side)
        for i in rest.indices { rest[i] = mix(soft[i], rest[i], smooth(0.86, 0.25, rest[i])) }
        key = blurred(blurred(key, 1), side).enumerated().map { mix($1, key[$0], 0.35) }
    }

    /// Key in x, everything else in y. Fully lit beyond the edge.
    @inline(__always) func light(_ x: Float, _ z: Float) -> V2 {
        let u = (x + reach) / (2 * reach) * Float(Self.side - 1), v = (z + reach) / (2 * reach) * Float(Self.side - 1)
        guard u >= 0, v >= 0, u < Float(Self.side - 1), v < Float(Self.side - 1) else { return V2(1, 1) }
        let column = Int(u), row = Int(v), at = row * Self.side + column
        let fx = u - Float(column), fy = v - Float(row)
        @inline(__always) func read(_ values: [Float]) -> Float {
            values.withUnsafeBufferPointer { mix(mix($0[at], $0[at + 1], fx), mix($0[at + Self.side], $0[at + Self.side + 1], fx), fy) }
        }
        return V2(read(key), read(rest))
    }
}

/// Which directions each vertex can see out in. Worked out once for a shape, whatever it is made of.
struct Openness: Sendable {
    static let words = 32
    static let directions = (0..<words * 8).map { RoomTables.spread($0, of: words * 8) }
    /// The same, eight at a time to match the bytes.
    private static let eights = (0..<words).map { word in Eight { directions[word * 8 + $0] } }

    private struct Eight {
        var x = SIMD8<Float>.zero, y = SIMD8<Float>.zero, z = SIMD8<Float>.zero

        init(_ direction: (Int) -> V3) {
            for i in 0..<8 { (x[i], y[i], z[i]) = (direction(i).x, direction(i).y, direction(i).z) }
        }
    }

    /// The values whose bit is set, and nothing for the rest.
    @inline(__always) private static func chosen(_ values: SIMD8<Float>, _ byte: UInt8) -> SIMD8<Float> {
        let bits = SIMD8<Int32>(1, 2, 4, 8, 16, 32, 64, 128)
        return SIMD8<Float>.zero.replacing(with: values, where: SIMD8(repeating: Int32(byte)) & bits .!= 0)
    }

    private let vertexBits: [UInt8]
    private let groundBits: [UInt8]
    private let middle: V3
    private let radius: Float
    let groundReach: Float

    init(_ mesh: Mesh, middle: V3, radius: Float) {
        self.middle = middle
        self.radius = radius
        groundReach = radius * 3.2
        let count = mesh.vertices.count, cells = Ground.side * Ground.side, words = Self.words
        var vertexBits = [UInt8](repeating: 0, count: count * words), groundBits = [UInt8](repeating: 0, count: cells * words)
        let reach = groundReach
        vertexBits.withUnsafeMutableBufferPointer { vertexBits in
            groundBits.withUnsafeMutableBufferPointer { groundBits in
                guard let v = vertexBits.baseAddress, let g = groundBits.baseAddress else { return }
                let (forVertices, forGround) = (Shared(v), Shared(g))
                // Each pass owns one byte of every entry.
                DispatchQueue.concurrentPerform(iterations: words) { word in
                    for bit in 0..<8 {
                        let direction = Self.directions[word * 8 + bit]
                        let map = DepthMap(toward: direction, middle: middle, radius: radius, vertices: mesh.vertices, triangles: mesh.coarse)
                        for i in 0..<count {
                            let vertex = mesh.vertices[i]
                            guard simd_dot(vertex.normal, direction) > 0 else { continue }
                            if map.isLit(vertex.at + vertex.normal * (radius * 0.012), bias: radius * 0.012) { forVertices[i * words + word] |= 1 << bit }
                        }
                        guard direction.y > 0 else { continue }
                        let over = mesh.coarseGlass.isEmpty ? map
                            : DepthMap(toward: direction, middle: middle, radius: radius, vertices: mesh.vertices, triangles: mesh.coarse + mesh.coarseGlass)
                        for i in 0..<cells where over.isLit(Ground.point(i, reach: reach), bias: radius * 0.004) {
                            forGround[i * words + word] |= 1 << bit
                        }
                    }
                }
            }
        }
        self.vertexBits = vertexBits
        self.groundBits = groundBits
    }

    /// One for each direction, side by side.
    private func depthMaps(_ directions: [V3], _ mesh: Mesh, _ triangles: [SIMD3<UInt32>]) -> [DepthMap] {
        var maps = [DepthMap?](repeating: nil, count: directions.count)
        maps.withUnsafeMutableBufferPointer { maps in
            guard let base = maps.baseAddress else { return }
            let maps = Shared(base)
            DispatchQueue.concurrentPerform(iterations: directions.count) { i in
                maps[i] = DepthMap(toward: directions[i], middle: middle, radius: radius, vertices: mesh.vertices, triangles: triangles)
            }
        }
        return maps.compactMap { $0 }
    }

    /// How much of the light that would reach each vertex does, for a room turned by `turn` relative to the object.
    /// Key in x, everything else in y.
    func light(_ mesh: Mesh, tables: RoomTables, turn: Turn) -> (vertices: [V2], ground: Ground) {
        let words = Self.words, room = tables.room
        let strengths = Self.directions.map { d -> Float in
            let light = room.others.reduce(room.walls(turn.apply(d), blur: 0.3)) { $0 + $1.seen(from: turn.apply(d), blur: 0.3) }
            return (light.x + light.y + light.z) / 3 + 0.004
        }
        let eights = Self.eights
        let strong = (0..<words).map { word in SIMD8<Float>((0..<8).map { strengths[word * 8 + $0] }) }
        let keys = room.key.points(4).map(turn.undo)
        let maps = depthMaps(keys, mesh, mesh.coarse)
        let overTable = mesh.coarseGlass.isEmpty ? maps : depthMaps(keys, mesh, mesh.coarse + mesh.coarseGlass)
        let cells = Ground.side * Ground.side
        var ground = Ground(reach: groundReach, key: .init(repeating: 1, count: cells), rest: .init(repeating: 1, count: cells))
        let openSky = zip(Self.directions, strengths).reduce(Float(0)) { $1.0.y > 0 ? $0 + $1.0.y * $1.1 : $0 }
        let reach = groundReach, radius = radius, side = Ground.side
        ground.key.withUnsafeMutableBufferPointer { key in
            ground.rest.withUnsafeMutableBufferPointer { rest in
                guard let k = key.baseAddress, let r = rest.baseAddress else { return }
                let (key, rest) = (Shared(k), Shared(r))
                // From above only, and weaker the lower it comes from.
                let falling = (0..<words).map { strong[$0] * eights[$0].y.clamped(lowerBound: .zero, upperBound: .one) }
                DispatchQueue.concurrentPerform(iterations: side) { row in
                    for i in row * side..<(row + 1) * side {
                        let point = Ground.point(i, reach: reach)
                        // Fades to fully lit at the rim, so the picture never ends in an edge.
                        let far = smooth(0.62, 0.98, simd_length(point) / reach)
                        var sum = SIMD8<Float>.zero
                        for word in 0..<words { sum += Self.chosen(falling[word], groundBits[i * words + word]) }
                        rest[i] = mix(sum.sum() / openSky, 1, far)
                        key[i] = mix(overTable.reduce(Float(0)) { $0 + $1.lit(point, bias: radius * 0.004) } / Float(overTable.count), 1, far)
                    }
                }
            }
        }

        ground.soften()

        let count = mesh.vertices.count
        var light = [V2](repeating: V2(1, 1), count: count)
        let table = ground
        light.withUnsafeMutableBufferPointer { light in
            guard let base = light.baseAddress else { return }
            let light = Shared(base)
            let chunk = 1024
            DispatchQueue.concurrentPerform(iterations: (count + chunk - 1) / chunk) { part in
                for i in part * chunk..<min((part + 1) * chunk, count) {
                    let vertex = mesh.vertices[i]
                    let (nx, ny, nz) = (vertex.normal.x, vertex.normal.y, vertex.normal.z)
                    var seen = SIMD8<Float>.zero, all = SIMD8<Float>.zero
                    for word in 0..<words {
                        let d = eights[word]
                        let facing: SIMD8<Float> = d.x * nx + d.y * ny + d.z * nz
                        let arriving = facing.replacing(with: 0, where: facing .< 0) * strong[word]
                        all += arriving
                        let byte = vertexBits[i * words + word]
                        guard byte != 0 else { continue }
                        var open = Self.chosen(arriving, byte)
                        // The directions run from straight up to straight down.
                        if word >= words / 2 {
                            for lane in 0..<8 where open[lane] > 0 && d.y[lane] < -0.02 {
                                // Looking down at the table, which may itself be in shadow.
                                let away = vertex.at.y / d.y[lane]
                                let floor = table.light(vertex.at.x - d.x[lane] * away, vertex.at.z - d.z[lane] * away)
                                open[lane] *= 0.45 * floor.x + 0.55 * floor.y
                            }
                        }
                        seen += open
                    }
                    let lifted = vertex.at + vertex.normal * (radius * 0.012)
                    var key: Float = 0
                    for map in maps { key += map.lit(lifted, bias: radius * 0.012) }
                    light[i] = V2(key / Float(maps.count), seen.sum() / (all.sum() + 1e-5))
                }
            }
        }
        return (light, ground)
    }
}
