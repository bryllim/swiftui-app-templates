import CoreGraphics
import Foundation

/// How a stone looks at one moment. Every mood is a set of these numbers.
public struct StoneFinish: Hashable, Sendable {
    /// 0 is dry and matt, 1 is just out of the water.
    public var wet: Double
    /// The lamp the sand is lit by.
    public var key: Double
    /// Soft light from the whole sky.
    public var fill: Double
    /// Light coming round the far edge.
    public var rim: Double
    /// 0 is whole. At 1 a hairline runs across with light in it.
    public var crack: Double

    public init(wet: Double, key: Double, fill: Double, rim: Double, crack: Double = 0) {
        self.wet = wet
        self.key = key
        self.fill = fill
        self.rim = rim
        self.crack = crack
    }
}

/// Everything a picture of a stone depends on.
public struct StoneScene: Hashable, Sendable {
    public enum Part: Hashable, Sendable {
        case body
        /// Only the light round the rim, for a light that travels.
        case edge
    }

    public var outline: Outline
    public var finish: StoneFinish
    public var scale: CGFloat
    public var isDark: Bool
    public var part: Part
    public var bearing: Double

    public init(outline: Outline, finish: StoneFinish, scale: CGFloat, isDark: Bool, part: Part = .body, bearing: Double) {
        self.outline = outline
        self.finish = finish
        self.scale = scale
        self.isDark = isDark
        self.part = part
        self.bearing = bearing
    }

    /// The side of the square the picture covers, in points, with the stone in the middle.
    public var side: CGFloat { (CGFloat(outline.extent) * 2 + 4).rounded(.up) }
}

/// Lights a pebble one pixel at a time: what its polish reflects, over what its rock scatters.
public enum StonePainter {
    public static func picture(_ scene: StoneScene) -> CGImage? {
        let side = Int((scene.side * scene.scale).rounded())
        guard side > 2 else { return nil }
        let bitmap = Bitmap(width: side, height: side)
        let studio = Studio(scene)
        eachRow(of: side) { row in
            let out = bitmap.pixels + row * side
            for column in 0..<side { out[column] = studio.pixel(column, row, side: side) }
        }
        return bitmap.picture()
    }
}

private struct Studio: Sendable {
    let scene: StoneScene
    let radius: Float, step: Float
    let wet: Float, key: Float, fill: Float, rim: Float, crack: Float
    /// Towards the lamp, and across it.
    let lamp: SIMD3<Float>, across: SIMD3<Float>, up: SIMD3<Float>
    let lumps = Drift(seed: 71), veins = Drift(seed: 5)
    let fissure: Fissure

    private static let tall: Float = 0.62

    init(_ scene: StoneScene) {
        self.scene = scene
        radius = scene.outline.radius
        step = 1 / Float(scene.scale)
        wet = Float(scene.finish.wet)
        key = Float(scene.finish.key)
        fill = Float(scene.finish.fill)
        rim = Float(scene.finish.rim)
        crack = Float(scene.finish.crack)
        // The lamp is lifted for the stone: at the sand's own angle its reflection would sit
        // right on the rim, where nobody could read the shape from it.
        let bearing = Float(scene.bearing) * .pi / 180, height: Float = 40 * .pi / 180
        lamp = SIMD3(sin(bearing) * cos(height), -cos(bearing) * cos(height), sin(height))
        across = unit(SIMD3(-lamp.y, lamp.x, 0))
        up = cross(lamp, across)
        fissure = Fissure(radius: scene.outline.radius)
    }

    /// 0 in the middle, 1 at the edge.
    @inline(__always)
    private func reach(_ x: Float, _ y: Float) -> Float {
        let length = (x * x + y * y).squareRoot()
        guard length > 0.0001 else { return 0 }
        return length / (radius + scene.outline.push(x / length, y / length))
    }

    func pixel(_ column: Int, _ row: Int, side: Int) -> UInt32 {
        let half = Float(side) / 2
        let x = (Float(column) + 0.5 - half) * step, y = (Float(row) + 0.5 - half) * step
        let place = reach(x, y)
        let edge = clamp((1 - place) * radius / step + 0.5, 0, 1)
        guard edge > 0 else { return 0 }
        let normal = self.normal(x, y, place: min(place, 0.999))
        return scene.part == .edge ? edgePixel(normal, place: place, alpha: edge) : body(x, y, normal, place: place, alpha: edge)
    }

    /// Which way the surface faces. A pebble is flatter on top than a ball and turns away
    /// faster near its edge, and years in a river leave it very slightly uneven.
    private func normal(_ x: Float, _ y: Float, place: Float) -> SIMD3<Float> {
        let power: Float = 2.35, bend: Float = 0.56
        let h: Float = radius * 0.01
        let gx = (reach(x + h, y) - reach(x - h, y)) / (2 * h), gy = (reach(x, y + h) - reach(x, y - h)) / (2 * h)
        let raised = pow(max(place, 0.0001), power - 1)
        let fall = Self.tall * radius * bend * power * raised * pow(max(1 - raised * place, 0.012), bend - 1)
        let k = 1.9 / radius
        let lump = radius * 0.045
        let lx = (lumps.at((x + h) * k + 5, y * k + 5) - lumps.at((x - h) * k + 5, y * k + 5)) / (2 * h) * lump
        let ly = (lumps.at(x * k + 5, (y + h) * k + 5) - lumps.at(x * k + 5, (y - h) * k + 5)) / (2 * h) * lump
        return unit(SIMD3(fall * gx - lx, fall * gy - ly, 1))
    }

    private func body(_ x: Float, _ y: Float, _ smoothNormal: SIMD3<Float>, place: Float, alpha: Float) -> UInt32 {
        let grit = Grit.shared
        // Rock is not a flat colour: fine crystals, a few pale flecks, and pits where gas was.
        let column = Int((x + 400) / step), row = Int((y + 400) / step)
        let fine = grit.bump.values[(row % grit.bump.side) * grit.bump.side + column % grit.bump.side]
        let mottle = grit.clump.values[(row % grit.clump.side) * grit.clump.side + column % grit.clump.side]
        let detail = smooth(16, 40, radius)
        let fleck = crystal(x, y) * detail
        let pit = smooth(0.75, 1.25, mottle) * detail

        let dry = 1 - wet
        let rough = (fine * 0.05 + mottle * 0.035) * detail * mix(0.06, 1.5, dry)
        let normal = unit(smoothNormal + SIMD3(rough, -rough * 0.7, 0))

        // What the rock itself scatters. Water fills the surface and darkens it.
        let facing = dot(normal, lamp)
        let wrapped = clamp((facing + 0.12) / 1.12, 0, 1)
        var albedo = mix(0.026, 0.0036, wet) * (1 + (mottle * 0.16 + fine * 0.2) * detail)
        albedo += fleck * mix(0.060, 0.030, wet)
        albedo *= 1 - pit * mix(0.45, 0.15, wet)
        let ambient = (0.10 + 0.24 * normal.z) * fill * (scene.isDark ? 1 : 1.5)
        var light = albedo * (wrapped * key * 2.3 + ambient)

        // What the polish reflects.
        let mirror = SIMD3(2 * normal.z * normal.x, 2 * normal.z * normal.y, 2 * normal.z * normal.z - 1)
        let grazing = pow(1 - clamp(normal.z, 0, 1), 5)
        let polish = mix(0.018, 0.045, wet) + mix(0.10, 0.80, wet) * grazing
        light += polish * room(mirror, x, y)
        light += softLobe(mirror) * key * mix(0.030, 0.034, wet)
        light += rim * 0.5 * edgeLight(normal, place: place) * max(0.25, -(normal.x * lamp.x + normal.y * lamp.y))
        light += fleck * pow(max(dot(mirror, lamp), 0), 6) * 0.12 * key

        // The last of the stone before it goes into the sand sees almost nothing.
        light *= mix(0.35, 1, smooth(0, 0.07, 1 - place))
        if crack > 0 { light = fissure.lit(light, x, y, amount: crack, place: place) }
        return Print.pixel(light, alpha: alpha, isDark: scene.isDark)
    }

    /// The things around the stone, looked up by direction: one long window of light, a dim sky,
    /// and below the horizon the sand itself, ridges and all.
    private func room(_ mirror: SIMD3<Float>, _ x: Float, _ y: Float) -> Float {
        let sharp = mix(0.5, 0.13, wet)
        var light = Float(0)
        let ahead = dot(mirror, lamp)
        if ahead > 0.05 {
            let a = dot(mirror, across) / ahead, b = dot(mirror, up) / ahead
            // Long, and gone before it reaches its ends, as light through a gap in blinds is.
            let ends = max(1 - a * a * 1.7, 0)
            let window = ends * ends * (1 - smooth(0.15 - sharp, 0.15 + sharp, abs(b)))
            // It is stronger at one end, so the reflection has a head and a tail.
            light += window * key * mix(3.4, 26, wet) * clamp(0.75 - 0.75 * a, 0, 1.3)
        }
        let toLamp = clamp(0.5 + 0.5 * (mirror.x * lamp.x + mirror.y * lamp.y), 0, 1)
        let sky = fill * (scene.isDark ? 0.02 + 0.55 * toLamp * toLamp * toLamp : 0.16 + 0.95 * toLamp * toLamp) * (0.4 + 0.6 * max(mirror.z, 0))
        // Rings nearest the stone show in its flank as a slow unevenness.
        let travel = (radius * 0.22) / max(-mirror.z, 0.2)
        let far = scene.outline.distance(x + mirror.x * travel, y + mirror.y * travel)
        let ridge = 0.8 + 0.2 * sin(far / 14 * 2 * .pi) * smooth(50, 6, far)
        let sand = (scene.isDark ? 0.17 : 0.50) * ridge * (0.12 + 0.88 * toLamp) * (0.4 + 0.6 * key)
        // The horizon is soft: sand scatters light along it.
        return light + mix(sand, sky, smooth(-0.4, 0.35, mirror.z))
    }

    /// Pale crystals, scattered one to a patch and never two alike.
    private func crystal(_ x: Float, _ y: Float) -> Float {
        let patch: Float = 5.2
        let px = (x + 400) / patch, py = (y + 400) / patch
        let cx = px.rounded(.down), cy = py.rounded(.down)
        let tile = Grit.shared.glint
        let at = (Int(cy) * 37 % tile.side) * tile.side + Int(cx) * 53 % tile.side
        let chance = tile.values[at], dx = tile.values[(at + 1) % tile.values.count], dy = tile.values[(at + 2) % tile.values.count]
        guard chance > 0.42 else { return 0 }
        let size = 0.16 + 1.3 * (chance - 0.42) * (chance - 0.42)
        let gapX = (px - cx - 0.5 - dx * 0.34) * patch, gapY = (py - cy - 0.5 - dy * 0.34) * patch
        // Slightly long in one direction, as crystals are.
        let gap = (gapX * gapX * (1 + 0.6 * dy) + gapY * gapY * (1 - 0.6 * dy) + gapX * gapY * dx).magnitude.squareRoot()
        return (1 - smooth(size * 0.5, size + 0.35, gap)) * (0.35 + 0.65 * chance)
    }

    private func softLobe(_ mirror: SIMD3<Float>) -> Float {
        let toLamp = max(dot(mirror, lamp), 0)
        return pow(toLamp, mix(5, 9, wet))
    }

    @inline(__always)
    private func edgeLight(_ normal: SIMD3<Float>, place: Float) -> Float {
        let turned = 1 - clamp(normal.z, 0, 1)
        return pow(turned, 3.2) * (1 - smooth(0.985, 1.0, place) * 0.6)
    }

    /// White, with only its strength changing, so a mask can choose where it is lit.
    private func edgePixel(_ normal: SIMD3<Float>, place: Float, alpha: Float) -> UInt32 {
        let light = clamp(edgeLight(normal, place: place) * 1.5, 0, 1) * alpha
        let r = UInt32(light * 226), g = UInt32(light * 238), b = UInt32(light * 255), a = UInt32(light * 255)
        return a << 24 | r << 16 | g << 8 | b
    }
}

/// The hairline across a stone that has split.
private struct Fissure: Sendable {
    private let points: [SIMD2<Float>]
    private let radius: Float
    private let ragged = Drift(seed: 23)

    init(radius: Float) {
        self.radius = radius
        // From the lit shoulder to the far side. Each straight run is broken in the middle by
        // less and less, which is how a real break wanders.
        var random = Sequence64(seed: 41)
        var line: [SIMD2<Float>] = [SIMD2(-0.30, -0.84), SIMD2(-0.02, -0.18), SIMD2(0.02, 0.22), SIMD2(0.34, 0.84)]
        var swing: Float = 0.10
        for _ in 0..<5 {
            var next = [line[0]]
            for index in 1..<line.count {
                let a = line[index - 1], b = line[index], run = b - a
                let middle = a + run * (0.4 + 0.2 * random.next()) + SIMD2(-run.y, run.x) * (random.next() - 0.5) * swing * 4
                next += [middle, b]
            }
            line = next
            swing *= 0.98
        }
        points = line.map { $0 * radius }
    }

    func lit(_ light: Float, _ x: Float, _ y: Float, amount: Float, place: Float) -> Float {
        var nearest = Float.greatestFiniteMagnitude, along = Float(0)
        let here = SIMD2(x, y)
        for index in 1..<points.count {
            let a = points[index - 1], line = points[index] - a
            let t = clamp((((here - a) * line).sum()) / (line * line).sum(), 0, 1)
            let gap = here - a - line * t
            let distance = (gap * gap).sum().squareRoot()
            if distance < nearest { (nearest, along) = (distance, (Float(index - 1) + t) / Float(points.count - 1)) }
        }
        // Widest in the middle, closed at both ends, and ragged: the two sides never quite match.
        let bite = ragged.at(x / radius * 11 + 9, y / radius * 11 + 9)
        let open = sin(along * .pi) * (0.72 + 0.55 * bite)
        let width = max(radius * 0.0054, 0.24) * max(0.22 + 1.05 * open, 0.12)
        let inside = 1 - smooth(width * 0.55, width * 1.25, nearest)
        let lip = (1 - smooth(width, width * 4.2, nearest)) * (1 - inside)
        let glow = 1 / (1 + pow(nearest / (radius * 0.07), 2))
        let strength = amount * (0.25 + 0.75 * open)
        return light * (1 - lip * 0.85 * amount) * (1 - inside * amount) + inside * strength * 0.95 + glow * strength * 0.035
    }
}

/// The stone's own darkroom: more contrast than the sand, and highlights that hold.
private enum Print {
    static func pixel(_ light: Float, alpha: Float, isDark: Bool) -> UInt32 {
        let held = light / (1 + light * 0.72) * 1.28
        let value = clamp(held <= 0.0031308 ? held * 12.92 : 1.055 * pow(held, 1 / 2.4) - 0.055, 0, 1)
        let cool = 1 - value
        let r = value * (1 - 0.035 * cool), g = value * (1 - 0.012 * cool), b = value * (1 + 0.03 * cool)
        let scale = alpha * 255
        return UInt32(alpha * 255 + 0.5) << 24 | UInt32(clamp(r, 0, 1) * scale + 0.5) << 16
            | UInt32(clamp(g, 0, 1) * scale + 0.5) << 8 | UInt32(clamp(b, 0, 1) * scale + 0.5)
    }
}

@inline(__always) private func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { (a * b).sum() }
@inline(__always) private func unit(_ a: SIMD3<Float>) -> SIMD3<Float> { a / dot(a, a).squareRoot() }
@inline(__always) private func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
    SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
