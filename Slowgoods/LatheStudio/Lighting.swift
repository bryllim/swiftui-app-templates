import simd

/// The two rooms objects are photographed in.
public enum Studio: Int, Sendable, CaseIterable {
    /// White floor and backdrop, a large soft key from the upper left, black cards out of frame either side.
    /// The cards are what give white porcelain an edge against a white page.
    case gallery
    /// Black room, one hard strip raking in from behind the left shoulder and a thin one on the right.
    case night
}

/// A softbox: a rectangle of light in some direction, with soft edges.
struct Softbox {
    let facing: V3, right: V3, up: V3
    let half: V2
    let edge: Float
    let light: V3
    /// How much dimmer the right-hand edge is than the left. A graded light gives a highlight one crisp side and one that melts.
    let grade: Float

    /// Angles in degrees. Zero azimuth is the camera's side, positive to the right.
    init(azimuth: Float, elevation: Float, half: V2, edge: Float = 0.08, grade: Float = 0, light: V3) {
        let (a, e) = (azimuth * .pi / 180, elevation * .pi / 180)
        facing = V3(sinf(a) * cosf(e), sinf(e), cosf(a) * cosf(e))
        right = unit(simd_cross(V3(0, 1, 0), facing))
        up = simd_cross(facing, right)
        (self.half, self.edge, self.light, self.grade) = (half, edge, light, grade)
    }

    /// `blur` is how far the surface smears what it reflects.
    @inline(__always) func seen(from d: V3, blur: Float) -> V3 {
        let depth = simd_dot(d, facing)
        guard depth > 0.05 else { return .zero }
        let across = simd_dot(d, right) / depth, x = abs(across), y = abs(simd_dot(d, up)) / depth
        let soft = edge + blur
        let fall = 1 - grade * smooth(-half.x, half.x, across)
        return light * (fall * (1 - smooth(half.x - soft, half.x + soft, x)) * (1 - smooth(half.y - soft * 2, half.y + soft * 2, y)))
    }

    func points(_ side: Int) -> [V3] {
        (0..<side * side).map { i in
            let u = (Float(i % side) + 0.5) / Float(side) * 2 - 1, v = (Float(i / side) + 0.5) / Float(side) * 2 - 1
            return unit(facing + right * (u * half.x) + up * (v * half.y))
        }
    }
}

struct Room: Sendable {
    let studio: Studio
    /// The light that throws the shadow.
    let key: Softbox
    let others: [Softbox]
    /// How bright the floor is, for what the undersides see.
    let floor: V3

    static let gallery = Room(
        studio: .gallery,
        key: Softbox(azimuth: -52, elevation: 36, half: V2(0.42, 0.95), edge: 0.035, grade: 0.7, light: V3(5.5, 5.45, 5.35)),
        others: [Softbox(azimuth: 82, elevation: 16, half: V2(0.11, 1.15), edge: 0.04, light: V3(2.0, 2.05, 2.15)),
                 Softbox(azimuth: 180, elevation: 78, half: V2(0.9, 0.6), edge: 0.3, light: V3(0.9, 0.9, 0.9))],
        floor: V3(0.80, 0.80, 0.80))

    static let night = Room(
        studio: .night,
        key: Softbox(azimuth: -104, elevation: 34, half: V2(0.3, 1.1), edge: 0.04, grade: 0.55, light: V3(13.5, 13.2, 12.8)),
        others: [Softbox(azimuth: 128, elevation: 22, half: V2(0.11, 1.2), edge: 0.04, light: V3(4.6, 4.8, 5.2)),
                 Softbox(azimuth: -30, elevation: 66, half: V2(0.6, 0.3), edge: 0.3, light: V3(0.55, 0.55, 0.58)),
                 // Barely there, so faces turned to the camera are not lost.
                 Softbox(azimuth: 14, elevation: 24, half: V2(0.8, 0.5), edge: 0.5, light: V3(0.22, 0.22, 0.23))],
        floor: V3(0.016, 0.016, 0.017))

    static func of(_ studio: Studio) -> Room { studio == .gallery ? gallery : night }

    /// Walls and floor, without the lamps.
    @inline(__always) func walls(_ d: V3, blur: Float) -> V3 {
        let ground = 1 - smooth(-0.10 - blur * 0.8, 0.05 + blur * 0.8, d.y)
        switch studio {
        case .gallery:
            let behind = -d.z
            var wall = mix(0.26, 1.0, smooth(-0.45 - blur, 0.7 + blur, behind))
            // The camera and whoever is holding it.
            wall *= 1 - 0.3 * (1 - smooth(0.05, 0.75 + blur, simd_length(V3(d.x, d.y - 0.12, d.z - 1))))
            let flat = max((d.x * d.x + d.z * d.z).squareRoot(), 1e-4)
            let across = abs(d.x) / flat
            let card = behind > 0 ? smooth(0.10 - blur, 0.24 + blur, across) * (1 - smooth(0.93 - blur, 1.0 + blur, across)) : 0
            let low = 1 - smooth(0.62 - blur, 0.8 + blur, d.y)
            let tone = V3(repeating: wall * (1 - 0.95 * card * low))
            // The floor darkens towards the cards as well.
            let floorTone = floor * (0.62 + 0.38 * smooth(-0.8, 0.5, behind)) * (1 - 0.55 * card * smooth(-0.55, 0.0, d.y))
            return mix(tone, floorTone, ground)
        case .night:
            let wall = 0.006 + 0.022 * smooth(-0.2, 1, d.y)
            // The rake catches the floor on its own side.
            let pool = 0.09 * smooth(0.95, -0.4, d.x) * smooth(-0.9, 0.6, -d.z)
            return mix(V3(repeating: wall), floor + V3(repeating: pool), ground)
        }
    }

    @inline(__always) func seen(_ d: V3, blur: Float) -> V3 {
        var light = walls(d, blur: blur) + key.seen(from: d, blur: blur)
        for lamp in others { light += lamp.seen(from: d, blur: blur) }
        return light
    }
}

/// The room, blurred to several degrees and looked up from tables, because it is asked for several times a pixel.
final class RoomTables: Sendable {
    static let gallery = RoomTables(.gallery)
    static let night = RoomTables(.night)
    static func of(_ studio: Studio) -> RoomTables { studio == .gallery ? gallery : night }

    let room: Room
    /// Sharp to very blurred.
    private let gloss: Kept<Octahedron>
    /// Light arriving at a matt surface, from the key and from everything else.
    let keyDiffuse: Octahedron
    let restDiffuse: Octahedron
    static let blurs: [Float] = [0, 0.06, 0.14, 0.28, 0.5, 0.85]

    private init(_ room: Room) {
        self.room = room
        gloss = Kept(Self.blurs.enumerated().map { index, blur in
            Octahedron(side: index == 0 ? 512 : index < 3 ? 192 : 96) { room.seen($0, blur: blur) }
        })
        let sky = (0..<900).map { Self.spread($0, of: 900) }
        let weight = Float(4 / 900.0)
        let keyLight = sky.map { room.key.seen(from: $0, blur: 0.04) }
        let restLight = sky.map { d in room.others.reduce(room.walls(d, blur: 0.05)) { $0 + $1.seen(from: d, blur: 0.05) } }
        func gather(_ light: [V3]) -> Octahedron {
            Octahedron(side: 40) { n in
                var sum = V3.zero
                for (d, l) in zip(sky, light) { sum += l * max(simd_dot(d, n), 0) }
                return sum * weight
            }
        }
        keyDiffuse = gather(keyLight)
        restDiffuse = gather(restLight)
    }

    /// Evenly spread directions.
    static func spread(_ i: Int, of count: Int) -> V3 {
        let y = 1 - (Float(i) + 0.5) / Float(count) * 2
        let r = (1 - y * y).squareRoot(), a = Float(i) * 2.399_963_2
        return V3(cosf(a) * r, y, sinf(a) * r)
    }

    @inline(__always) func reflection(_ d: V3, blur: Float) -> V3 {
        // The steps of `blurs`, written out because this runs several times a pixel.
        let level: Int, t: Float
        if blur <= 0.06 { (level, t) = (0, blur / 0.06) } else if blur <= 0.14 { (level, t) = (1, (blur - 0.06) / 0.08) } else if blur <= 0.28 { (level, t) = (2, (blur - 0.14) / 0.14) } else if blur <= 0.5 { (level, t) = (3, (blur - 0.28) / 0.22) } else { (level, t) = (4, min((blur - 0.5) / 0.35, 1)) }
        if t < 0.02 { return gloss[level][d] }
        return mix(gloss[level][d], gloss[level + 1][d], t)
    }
}

/// Values in memory that is never freed or changed. Only for the two rooms, which last as long as the app: an array here
/// would have every thread counting references to it at every pixel, which took longer than the shading.
private struct Kept<Value>: @unchecked Sendable {
    private let base: UnsafeMutableBufferPointer<Value>

    init(_ values: [Value]) {
        base = .allocate(capacity: values.count)
        _ = base.initialize(from: values)
    }

    @inline(__always) subscript(_ index: Int) -> Value { base[index] }
}

/// A table over every direction, folded from an octahedron so a lookup needs no trigonometry.
struct Octahedron: Sendable {
    private let side: Int
    private let texels: Kept<V3>

    init(side: Int, _ value: (V3) -> V3) {
        self.side = side
        var texels: [V3] = []
        texels.reserveCapacity(side * side)
        for row in 0..<side {
            for column in 0..<side {
                let u = Float(column) / Float(side - 1) * 2 - 1, v = Float(row) / Float(side - 1) * 2 - 1
                var d = V3(u, 1 - abs(u) - abs(v), v)
                if d.y < 0 {
                    d.x = (1 - abs(v)) * (u >= 0 ? 1 : -1)
                    d.z = (1 - abs(u)) * (v >= 0 ? 1 : -1)
                }
                texels.append(value(unit(d)))
            }
        }
        self.texels = Kept(texels)
    }

    @inline(__always) subscript(_ d: V3) -> V3 {
        let scale = 1 / (abs(d.x) + abs(d.y) + abs(d.z))
        var u = d.x * scale, v = d.z * scale
        if d.y < 0 { (u, v) = ((1 - abs(v)) * (u >= 0 ? 1 : -1), (1 - abs(u)) * (v >= 0 ? 1 : -1)) }
        let x = min(max((u * 0.5 + 0.5) * Float(side - 1), 0), Float(side) - 1.001)
        let y = min(max((v * 0.5 + 0.5) * Float(side - 1), 0), Float(side) - 1.001)
        let column = Int(x), row = Int(y), at = row * side + column
        let fx = x - Float(column), fy = y - Float(row)
        return mix(mix(texels[at], texels[at + 1], fx), mix(texels[at + side], texels[at + side + 1], fx), fy)
    }
}
