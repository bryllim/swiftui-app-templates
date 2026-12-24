import CoreGraphics
import Dispatch
import simd

/// An object ready to be photographed: its triangles, and what each point of it can see.
/// Making one takes a moment and is worth keeping. Its materials are chosen per picture.
public final class Model: Sendable {
    private let mesh: Mesh
    private let openness: Openness
    private let lamps: [Lamp]
    private let framing: Framing

    public init(_ prop: Prop) {
        let (radius, height) = Framing.measure(prop)
        var mesh = Mesh(prop.parts, detail: radius / 58)
        if mesh.triangles.count > Self.plenty {
            // Stacks and folds have more surface than their size suggests, and would turn slowly for no gain in looks.
            mesh = Mesh(prop.parts, detail: radius / 58 * (Float(mesh.triangles.count) / Float(Self.plenty)).squareRoot())
        }
        self.mesh = mesh
        framing = Framing(mesh, radius: radius, height: height, pitch: prop.pitch)
        openness = Openness(mesh, middle: framing.lens.middle, radius: radius)
        lamps = prop.lamps
    }

    /// Triangles.
    private static let plenty = 100_000
    /// In pixels. Anything smaller is drawn at twice the size first.
    private static let small: CGFloat = 640

    /// Violet to red. The fourth number is coverage, which every colour shares.
    private static let spectrum: [SIMD4<Float>] = [
        [0.30, 0.00, 0.75, 1], [0.12, 0.10, 1.00, 1], [0.00, 0.45, 0.90, 1], [0.00, 0.85, 0.45, 1], [0.20, 1.00, 0.10, 1],
        [0.70, 0.90, 0.00, 1], [1.00, 0.55, 0.00, 1], [1.00, 0.18, 0.00, 1], [0.60, 0.00, 0.00, 1]
    ]

    /// The outline's box in a picture, in pixels from the corner of the frame.
    public func outline(in shot: Shot) -> CGRect { framing.outline(in: shot, mesh) }

    /// Takes the picture. `materials` go to the parts in order. A `split` above zero parts the light
    /// into its colours by that angle, as a prism would.
    public func photograph(_ shot: Shot, materials: [Material], split: Float = 0) -> CGImage? {
        guard let (plain, table) = expose(shot, materials) else { return nil }
        guard split > 0 else { return Print.make(plain, table: table) }
        // One exposure for each of several colours of light, each with the lamps a little further round.
        var plate = Plate(width: plain.width, height: plain.height), total = SIMD4<Float>.zero
        for step in 0..<Self.spectrum.count {
            var turned = shot
            turned.light += split * (Float(step) / Float(Self.spectrum.count - 1) * 2 - 1)
            guard let (exposure, _) = expose(turned, materials) else { continue }
            let colour = Self.spectrum[step]
            total += colour
            for i in plate.pixels.indices { plate.pixels[i] += exposure.pixels[i] * colour }
        }
        for i in plate.pixels.indices { plate.pixels[i] /= total }
        return Print.make(plate, table: table)
    }

    private func expose(_ shot: Shot, _ materials: [Material]) -> (Plate, Table?)? {
        let width = Int(shot.frame.width + 2 * shot.margin), height = Int(shot.frame.height + 2 * shot.margin)
        guard width > 0, height > 0, let first = materials.first else { return nil }
        // One short is a mistake in a recipe, and is easier to spot as the wrong material than as a crash.
        let materials = materials + Array(repeating: first, count: max(Int(mesh.owner.max() ?? 0) + 1 - materials.count, 0))
        let tables = RoomTables.of(shot.studio), lens = framing.lens(for: shot, mesh)
        let turn = Turn(shot.yaw), lights = Turn(shot.light)
        let (open, ground) = openness.light(mesh, tables: tables, turn: Turn(shot.yaw - shot.light))
        let shader = Shader(tables: tables, turn: turn, lights: lights, eye: lens.eye, ground: ground, lamps: lamps, pixel: 1 / lens.scale, hasTable: shot.standsOnTable)

        var plate: Plate
        if shot.fit == .tight, max(shot.frame.width, shot.frame.height) < Self.small {
            // Glints on a wire are thinner than a pixel here and would break into dots, so look twice as closely and average.
            var close = lens
            close.scale *= 2
            close.centre *= 2
            let shader = Shader(tables: tables, turn: turn, lights: lights, eye: lens.eye, ground: ground, lamps: lamps, pixel: 1 / close.scale, hasTable: shot.standsOnTable)
            var double = Plate(width: width * 2, height: height * 2)
            Raster(mesh: mesh, materials: materials, open: open, shader: shader, lens: close, turn: turn, isMirrored: false).draw(into: &double)
            plate = double.halved()
        } else {
            plate = Plate(width: width, height: height)
            Raster(mesh: mesh, materials: materials, open: open, shader: shader, lens: lens, turn: turn, isMirrored: false).draw(into: &plate)
        }

        var table: Table?
        if shot.standsOnTable, shot.margin > 0 {
            // A third of the size is enough: a reflection in a matt table is soft.
            var small = Plate(width: width / 3 + 1, height: height / 3 + 1)
            var wide = lens
            wide.scale /= 3
            wide.centre /= 3
            let shader = Shader(tables: tables, turn: turn, lights: lights, eye: lens.eye, ground: ground, lamps: lamps, pixel: 1 / wide.scale, hasTable: false)
            Raster(mesh: mesh, materials: materials, open: open, shader: shader, lens: wide, turn: turn, isMirrored: true, depth: framing.height * 0.14).draw(into: &small)
            table = Table(studio: shot.studio, reflection: small, ground: ground, lens: lens, turn: turn, reach: openness.groundReach, size: V2(Float(width), Float(height)), margin: Float(shot.margin))
        }
        return (plate, table)
    }
}

private extension Plate {
    func halved() -> Plate {
        var half = Plate(width: width / 2, height: height / 2)
        for y in 0..<half.height {
            for x in 0..<half.width {
                let at = y * 2 * width + x * 2
                half.pixels[y * half.width + x] = (pixels[at] + pixels[at + 1] + pixels[at + width] + pixels[at + width + 1]) / 4
            }
        }
        return half
    }
}

/// What the table shows round the object: its shadow and a faint reflection, or a pool of light at night.
struct Table {
    let studio: Studio
    let reflection: Plate
    let ground: Ground
    let lens: Lens
    let turn: Turn
    let reach: Float
    let size: V2
    let margin: Float

    @inline(__always) func pixel(_ x: Int, _ y: Int) -> SIMD4<Float> {
        guard let hit = lens.table(Float(x) + 0.5, Float(y) + 0.5) else { return .zero }
        let away = simd_length(V3(hit.x, 0, hit.z)) / reach
        guard away < 1 else { return .zero }
        // Nothing may still be showing where the picture stops.
        let gap = min(Float(x), size.x - Float(x), size.y - Float(y))
        let window = smooth(0, margin * 0.9, gap)
        let p = turn.undo(hit), light = ground.light(p.x, p.z)
        let mirror = reflection.sample((Float(x) + 0.5) / 3 - 0.5, (Float(y) + 0.5) / 3 - 0.5)
        switch studio {
        case .gallery:
            let shade = 1 - powf(max(0.34 * light.x + 0.66 * light.y, 0), 0.8)
            // White paper swallows the faint far end of a shadow, and left in it looks like dirt.
            let shadow = SIMD4<Float>(0.03, 0.03, 0.04, 1) * (powf(max(shade - 0.05, 0), 1.7) * 0.98 * window)
            let image = mirror * (0.11 * window)
            return shadow + image * (1 - shadow.w)
        case .night:
            let pool = smooth(0.44, 0.04, away) * light.x * 0.105 * smooth(1.1, -0.9, hit.x / reach * 1.4) * window
            let image = mirror * (0.30 * window)
            return SIMD4(pool, pool, pool * 1.03, pool) + image * (1 - pool)
        }
    }
}

/// Puts the object over its table and hands it over as an image.
enum Print {
    static func make(_ plate: Plate, table: Table?) -> CGImage? {
        let width = plate.width, height = plate.height
        let bytes = UnsafeMutablePointer<UInt32>.allocate(capacity: width * height)
        let output = Shared(bytes)
        plate.pixels.withUnsafeBufferPointer { pixels in
            guard let base = pixels.baseAddress else { return }
            let pixels = Shared(UnsafeMutablePointer(mutating: base))
            DispatchQueue.concurrentPerform(iterations: height) { y in
                for x in 0..<width {
                    var colour = pixels[y * width + x]
                    if let table, colour.w < 0.999 { colour += table.pixel(x, y) * (1 - colour.w) }
                    // Half a step of noise, or slow gradients show as bands.
                    if colour.w > 0 { colour += (Noise.cell(x, y, 1) - Noise.cell(x, y, 2)) * 0.75 / 255 }
                    let alpha = min(max(colour.w, 0), 1)
                    let c = simd_clamp(colour, .zero, SIMD4(repeating: alpha)) * 255 + 0.5
                    output[y * width + x] = UInt32(c.x) | UInt32(c.y) << 8 | UInt32(c.z) << 16 | UInt32(alpha * 255 + 0.5) << 24
                }
            }
        }
        let length = width * height * 4
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let data = CGDataProvider(dataInfo: nil, data: bytes, size: length, releaseData: { _, data, _ in data.deallocate() })
        else {
            bytes.deallocate()
            return nil
        }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data, decode: nil,
                       shouldInterpolate: true, intent: .defaultIntent)
    }
}
