import CoreGraphics
import Foundation

/// Photographs sand that does not exist.
///
/// 1. Work out the height of the sand at every pixel: grain, a slow unevenness, and ridges.
/// 2. Sweep once along the light, carrying the edge of the shadow down with it.
/// 3. Light every pixel by its slope against a lamp close to the horizon.
///
/// Three passes over a flat array, spread over every core. Call it away from the main thread
/// and keep the picture.
public enum SandPainter {
    public static func picture(_ scene: SandScene) -> CGImage? {
        let width = Int((scene.size.width * scene.scale).rounded()), height = Int((scene.size.height * scene.scale).rounded())
        guard width > 2, height > 2 else { return nil }
        let heights = Plane(width: width, height: height)
        defer { heights.free() }
        Contour(scene).fill(heights)
        let shadows = Plane(width: width, height: height)
        defer { shadows.free() }
        let lamp = Lamp(scene.light)
        ShadowSweep(lamp: lamp, scale: Float(scene.scale)).fill(shadows, from: heights)
        let bitmap = Bitmap(width: width, height: height)
        Exposure(scene: scene, lamp: lamp).develop(bitmap, heights: heights, shadows: shadows)
        return bitmap.picture()
    }

    /// Where the last ridge still stands and where it has slid back, as a mask: solid in patches,
    /// broken up between them. A mask that ends on a clean circle would look cut out with scissors.
    public static func crumble(size: CGSize, scale: CGFloat) -> CGImage? {
        let width = Int((size.width * scale).rounded()), height = Int((size.height * scale).rounded())
        guard width > 2, height > 2 else { return nil }
        let bitmap = Bitmap(width: width, height: height), noise = Drift(seed: 29), step = 1 / Float(scale)
        eachRow(of: height) { row in
            let out = bitmap.pixels + row * width, y = Float(row) * step
            for column in 0..<width {
                let x = Float(column) * step
                let patch = noise.at(x * 0.034 + 31, y * 0.034 + 17), loose = noise.at(x * 0.21 + 3, y * 0.21)
                let left = smooth(-0.62, 0.45, patch + loose * 0.5)
                out[column] = UInt32(left * 255) << 24
            }
        }
        return bitmap.picture()
    }
}

/// A direction to the light, worked out once.
struct Lamp: Sendable {
    /// Towards the light. `y` runs down the screen, `z` up out of it.
    let x: Float, y: Float, z: Float
    let strength: Float
    /// How far a shadow drops for each point it travels.
    let drop: Float

    init(_ light: SandScene.Light) {
        let bearing = Float(light.bearing) * .pi / 180, height = Float(light.height) * .pi / 180
        x = sin(bearing) * cos(height)
        y = -cos(bearing) * cos(height)
        z = sin(height)
        drop = tan(height)
        strength = Float(light.strength)
    }
}

// MARK: Height

/// The shape of the surface, in points above flat.
struct Contour: Sendable {
    private struct Rake: Sendable {
        var x: Float, y: Float
        var outline: Outline
        var spacing: Float
        var reach: Float
        /// The number of the ridge that breaks up, or one that is never reached.
        var frayed: Float
    }

    private let scene: SandScene
    private let rakes: [Rake]
    /// Where the lowest line runs, how many there are, and how far they reach at each column.
    private let furrows: (base: Float, lines: Float, reach: [Float])?
    private let slow = Drift(seed: 11), quick = Drift(seed: 29)
    private let grit = Grit.shared
    private static let stride = 8
    /// Past this many points apart, grooves get wider but no deeper.
    private static let deepest: Float = 8

    init(_ scene: SandScene) {
        self.scene = scene
        rakes = scene.plots.map {
            Rake(x: Float($0.centre.x), y: Float($0.centre.y), outline: $0.outline, spacing: Float($0.spacing),
                 reach: Float($0.spacing) * Float($0.rings), frayed: $0.isFrayed ? Float($0.rings - 1) : .infinity)
        }
        furrows = scene.furrows.map { furrows in
            // Looked up once for every column, as every row asks the same.
            let columns = Int((scene.size.width * scene.scale).rounded())
            return (Float(furrows.base), Float(furrows.lines), (0..<columns).map { Float(furrows.height(at: CGFloat($0) / scene.scale)) })
        }
    }

    func fill(_ plane: Plane) {
        let step = 1 / Float(scene.scale), width = plane.width
        let shiftX = Float(scene.origin.x), shiftY = Float(scene.origin.y)
        let bump = grit.bump, clump = grit.clump, across = Int(scene.origin.x * scene.scale), down = Int(scene.origin.y * scene.scale)
        let isRippled = scene.surface == .rippled
        // Ash is finer than volcanic sand, and lies flatter.
        let fine: Float = scene.isDark ? 0.07 : 0.058, heaped: Float = scene.isDark ? 0.062 : 0.04
        eachRow(of: plane.height) { row in
            let out = plane.row(row), y = Float(row) * step
            bump.values.withUnsafeBufferPointer { grains in clump.values.withUnsafeBufferPointer { heaps in
                let line = ((row + down) % bump.side) * bump.side, heapLine = ((row + down) % clump.side) * clump.side
                var column = across % bump.side, heapColumn = across % clump.side
                // The slow rise and fall is worked out once every few pixels and drawn straight between.
                let gy = y + shiftY, stride = Self.stride
                func rise(_ index: Int) -> Float {
                    let gx = Float(index) * step + shiftX
                    return slow.at(gx * 0.011, gy * 0.011) * 1.9 + slow.at(gx * 0.034 + 9, gy * 0.034) * 0.5
                }
                var rising = rise(0), climb = Float(0)
                for index in 0..<width {
                    if index % stride == 0 {
                        rising = rise(index)
                        climb = (rise(index + stride) - rising) / Float(stride)
                    }
                    let x = Float(index) * step
                    let gx = x + shiftX
                    var height = rising + climb * Float(index % stride)
                    if isRippled { height += ripple(gx, gy) }
                    if !rakes.isEmpty { height += raked(x, y, gx, gy) }
                    if let furrows { height += furrowed(furrows.base - y, furrows.lines, reach: furrows.reach[index], gx, gy) }
                    height += grains[line + column] * fine + heaps[heapLine + heapColumn] * heaped
                    out[index] = height
                    column += 1
                    if column == bump.side { column = 0 }
                    heapColumn += 1
                    if heapColumn == clump.side { heapColumn = 0 }
                }
            } }
        }
    }

    @inline(__always)
    private func ripple(_ x: Float, _ y: Float) -> Float {
        let sway = slow.at(x * 0.0055 + 3, y * 0.004 + 7) * 0.85 + quick.at(x * 0.016, y * 0.008) * 0.2
        let phase = (y * 0.03 + x * 0.008 + sway)
        let wave = phase - phase.rounded(.down)
        // Long up the side the wind comes from, short down the other.
        let shape = wave < 0.68 ? smooth(0, 0.68, wave) : 1 - smooth(0.68, 1, wave)
        return shape * 2.1 * (0.75 + 0.25 * quick.at(x * 0.02, y * 0.02 + 4))
    }

    /// The ridge under a point, if a rake has passed. Every ring is one whole ridge between the
    /// middles of two grooves, which is what lets a mask end on any ring without showing a step.
    @inline(__always)
    private func raked(_ x: Float, _ y: Float, _ gx: Float, _ gy: Float) -> Float {
        var nearest = Float.greatestFiniteMagnitude, chosen = -1
        for index in rakes.indices {
            let distance = rakes[index].outline.distance(x - rakes[index].x, y - rakes[index].y) - Float(SandScene.Plot.margin)
            if distance < nearest { (nearest, chosen) = (distance, index) }
        }
        guard chosen >= 0 else { return 0 }
        let rake = rakes[chosen]
        guard nearest > 0, nearest < rake.reach else { return 0 }
        let height = ridge(nearest / rake.spacing, spacing: rake.spacing, gx, gy, last: rake.frayed)
        let far = nearest / 150
        let softness = 1 / (1 + far * far * 0.55)
        return height * (0.42 + 0.58 * softness)
    }

    /// The ridge under a point when lines are raked across, `up` points above the lowest of them.
    @inline(__always)
    private func furrowed(_ up: Float, _ lines: Float, reach: Float, _ gx: Float, _ gy: Float) -> Float {
        guard up > 0, up < reach else { return 0 }
        return ridge(up / reach * lines, spacing: reach / lines, gx, gy, last: lines - 1)
    }

    /// One pass of the rake, `turns` ridges out from where it began.
    @inline(__always)
    private func ridge(_ turns: Float, spacing: Float, _ gx: Float, _ gy: Float, last: Float) -> Float {
        // No two passes are quite as far apart, or as deep, as the two before.
        let drift = quick.at(gx * 0.017 + turns * 0.41, gy * 0.017 - turns * 0.29)
        // The first pass starts exactly at the stone, or it would begin with a step.
        let steady = turns + drift * 0.24 * min(turns, 1), ring = steady.rounded(.down), place = steady - ring
        let pass = slow.at(ring * 0.83 + 5, ring * 0.37 + gx * 0.007 + gy * 0.005)
        // A hand leans a little differently on every lap.
        let lean = quick.at(gx * 0.045 + ring * 7.3, gy * 0.045 + ring * 3.1)
        let crumble = quick.at(gx * 0.31 + ring * 1.7, gy * 0.31)
        let crest = 0.5 + lean * 0.12 + crumble * 0.04
        let side = place < crest ? place / crest : (1 - place) / (1 - crest)
        let round = side * side * (3 - 2 * side)
        let sharp = side * side.squareRoot()
        var weight = 1 + 0.30 * pass + 0.18 * lean + 0.15 * crumble
        // Now and then the edge has slid back into the groove.
        weight *= 1 - 0.55 * smooth(0.42, 0.85, quick.at(gx * 0.062 + ring * 2.9, gy * 0.062 - ring * 4.7))
        if ring >= last { weight *= fray(gx, gy, place: place) }
        // A fine rake is pressed harder, or its grooves would be lost among the grains, and hardest in pale sand,
        // which shows them least. Its hand is also heavier over some rings than others: from arm's length lines
        // this close run together, and it is that slow change which still says a rake went round.
        let fine = smooth(4.6, 1.4, spacing)
        weight *= 1 + 0.55 * fine * slow.at(ring * spacing * 0.075 + 2, ring * spacing * 0.031 + gx * 0.004)
        let press = 0.27 + (scene.isDark ? 0.30 : 0.62) * fine
        return mix(round, sharp, 0.55) * min(spacing, Self.deepest) * press * weight
    }

    /// How much is left of the outermost ridge. It has nothing behind it to hold it up.
    @inline(__always)
    private func fray(_ gx: Float, _ gy: Float, place: Float) -> Float {
        let patch = quick.at(gx * 0.034 + 31, gy * 0.034 + 17), loose = quick.at(gx * 0.19 + 3, gy * 0.19)
        return smooth(-0.55, 0.5, patch + loose * 0.45 + 0.30 - place * 0.35)
    }
}

// MARK: Shadow

/// Carries the height of the shadow's edge from each row to the next, away from the light.
/// One comparison to a pixel, however low the light and however long the shadow.
struct ShadowSweep: Sendable {
    let lamp: Lamp
    let scale: Float

    func fill(_ out: Plane, from heights: Plane) {
        let width = out.width
        // How far to look across for each row up towards the light, and what is lost on the way.
        let slide = lamp.x / max(-lamp.y, 0.35)
        let whole = Int(slide.rounded(.down)), part = slide - slide.rounded(.down)
        let loss = lamp.drop * (1 + slide * slide).squareRoot() / scale
        for index in 0..<width { out.row(0)[index] = heights.row(0)[index] }
        for y in 1..<out.height {
            let here = heights.row(y), last = out.row(y - 1), next = out.row(y)
            for index in 0..<width {
                let left = min(max(index + whole, 0), width - 1), right = min(max(index + whole + 1, 0), width - 1)
                let edge = last[left] + (last[right] - last[left]) * part - loss
                next[index] = max(here[index], edge)
            }
        }
    }
}
