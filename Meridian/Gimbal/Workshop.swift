import CoreGraphics
import Dispatch
import Foundation
import simd

/// How a picture is to be taken.
public struct Shot: Sendable, Hashable {
    /// The side of the square picture, in pixels.
    public var side: Int
    /// The radius of the largest ring as a share of half the side. The rest is room for a shadow.
    public var fit: Float
    /// Looks per pixel along edges. Few while it turns, more once it is still.
    public var looks: Int

    public init(side: Int, fit: Float, looks: Int) {
        (self.side, self.fit, self.looks) = (side, fit, looks)
    }
}

/// Draws the instrument. Each pixel follows one ray to the first surface it meets and is coloured there;
/// pixels on an edge follow a few more and take the average. Rows are shared between the processor's cores.
public enum Workshop {
    private static let tile = 16

    public static func picture(of instrument: Instrument, in pose: Pose, _ shot: Shot) -> CGImage? {
        guard shot.side > 0, let memory = calloc(shot.side * shot.side, 4) else { return nil }
        let output = Shared(memory.assumingMemoryBound(to: UInt32.self))
        draw(instrument, pose, shot, output)
        guard let provider = CGDataProvider(dataInfo: nil, data: memory, size: shot.side * shot.side * 4, releaseData: { _, data, _ in
            free(UnsafeMutableRawPointer(mutating: data))
        }), let space = CGColorSpace(name: CGColorSpace.sRGB) else {
            free(memory)
            return nil
        }
        return CGImage(width: shot.side, height: shot.side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: shot.side * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    private static func draw(_ instrument: Instrument, _ pose: Pose, _ shot: Shot, _ output: Shared<UInt32>) {
        let side = shot.side, tiles = (side + tile - 1) / tile
        let rig = Rig(instrument, pose: pose)
        let arcs = Bench((instrument.globe?.legs ?? []).compactMap(Arc.init).sorted { !$0.isNext && $1.isNext })
        let pixel = 2 / (Float(side) * shot.fit)
        let map = Bench(partMap(rig, tiles: tiles, side: side, pixel: pixel))
        let ground = rig.studio.isBare ? Bench(backdrop(rig, side: side, pixel: pixel)) : nil
        let keyMemory = UnsafeMutablePointer<UInt8>.allocate(capacity: side * side)
        keyMemory.initialize(repeating: 0, count: side * side)
        defer { keyMemory.deallocate() }
        let keys = Shared(keyMemory)
        let looks = Bench(pattern(shot.looks))

        let viewer = Viewer(rig: rig, arcs: arcs, ground: ground, side: side, pixel: pixel)

        DispatchQueue.concurrentPerform(iterations: tiles) { row in
            for y in row * tile..<min((row + 1) * tile, side) {
                for x in 0..<side {
                    let mask = map[row * tiles + x / tile]
                    if mask == 0, ground == nil { continue }
                    let (colour, key) = viewer.look(Float(x) + 0.5, Float(y) + 0.5, mask)
                    keys[y * side + x] = key
                    output[y * side + x] = Print.bytes(colour, x, y)
                }
            }
        }
        DispatchQueue.concurrentPerform(iterations: tiles) { row in
            for y in max(row * tile, 1)..<max(min((row + 1) * tile, side - 1), 1) {
                for x in 1..<(side - 1) {
                    let at = y * side + x, key = keys[at]
                    // A pin is a few pixels across and as bright as a mirror, so every pixel of it is an edge.
                    guard key == Hit.pinKey || key != keys[at - 1] || key != keys[at + 1] || key != keys[at - side] || key != keys[at + side] else { continue }
                    let mask = map[row * tiles + x / tile]
                    var sum = V4.zero
                    for index in 0..<looks.count {
                        sum += viewer.look(Float(x) + looks[index].x, Float(y) + looks[index].y, mask).0
                    }
                    output[at] = Print.bytes(sum / Float(looks.count), x, y)
                }
            }
        }
    }

    /// Places inside a pixel, spread so that no two share a row or a column.
    private static func pattern(_ count: Int) -> [V2] {
        (0..<max(count, 1)).map { index in
            V2((Float(index) + 0.5) / Float(count), (Float(index) * 0.618034 + 0.31).truncatingRemainder(dividingBy: 1))
        }
    }

    /// Which parts could show in each tile, found by walking round every ring in short boxes. Most of the
    /// picture has nothing in it, and most of the rest has one ring.
    private static func partMap(_ rig: Rig, tiles: Int, side: Int, pixel: Float) -> [UInt8] {
        var map = [UInt8](repeating: 0, count: tiles * tiles)
        func mark(_ points: [V3], _ bit: UInt8) {
            var low = V2(repeating: .infinity), high = V2(repeating: -.infinity)
            for point in points {
                let scale = Rig.distance / (Rig.distance - point.z)
                let at = V2(point.x * scale / pixel + Float(side) / 2, Float(side) / 2 - point.y * scale / pixel)
                (low, high) = (simd_min(low, at), simd_max(high, at))
            }
            let x0 = max(Int(low.x - 2) / tile, 0), x1 = min(Int(max(high.x + 2, 0)) / tile, tiles - 1)
            let y0 = max(Int(low.y - 2) / tile, 0), y1 = min(Int(max(high.y + 2, 0)) / tile, tiles - 1)
            guard x0 <= x1, y0 <= y1 else { return }
            for y in y0...y1 { for x in x0...x1 { map[y * tiles + x] |= bit } }
        }
        let steps = 120
        for index in 0..<rig.rings.count {
            let ring = rig.rings[index]
            func corner(_ step: Int, _ radius: Float, _ z: Float) -> V3 {
                let angle = Float(step) / Float(steps) * 2 * .pi
                return ring.world(V3(cos(angle) * radius, sin(angle) * radius, z))
            }
            let outer = ring.outer * 1.001
            for step in 0..<steps {
                mark([step, step + 1].flatMap { s in [ring.inner, outer].flatMap { r in [corner(s, r, ring.half), corner(s, r, -ring.half)] } }, 1 << UInt8(index))
            }
        }
        if let globe = rig.globe {
            let r = globe.radius * 1.03
            mark([V3(-r, -r, 0), V3(r, r, 0)], Rig.globeBit)
        }
        for index in 0..<rig.pins.count {
            let pin = rig.pins[index], r = pin.seatRadius
            for sign: Float in [-1, 1] {
                let ends = [pin.axis * pin.from * sign, pin.axis * pin.to * sign]
                mark(ends.flatMap { [$0 - V3(r, r, 0), $0 + V3(r, r, 0)] }, Rig.pinBit)
            }
        }
        return map
    }

    // MARK: The shadow on the wall behind

    private static let cells = 96

    /// Shade on a white wall behind the instrument. It is soft enough that a coarse grid holds all of it.
    private static func backdrop(_ rig: Rig, side: Int, pixel: Float) -> [Float] {
        let over = simd_normalize(V3(-0.24, 0.36, 0.9)), depth: Float = -1.05
        let step = Float(side) / Float(cells - 1), scale = (Rig.distance - depth) / Rig.distance
        var grid = [Float](repeating: 0, count: cells * cells)
        grid.withUnsafeMutableBufferPointer { cellsOut in
            guard let base = cellsOut.baseAddress else { return }
            let out = Shared(base)
            DispatchQueue.concurrentPerform(iterations: cells) { row in
                for column in 0..<cells {
                    let x = (Float(column) * step - Float(side) / 2) * pixel, y = (Float(side) / 2 - Float(row) * step) * pixel
                    let point = V3(x * scale, y * scale, depth)
                    var light: Float = 1
                    for index in 0..<rig.rings.count {
                        let ring = rig.rings.base + index
                        light *= 1 - 0.62 * ring.pointee.shade(ring.pointee.local(point), toward: ring.pointee.over, softness: 0.085)
                    }
                    if let globe = rig.globe { light *= 1 - 0.7 * rig.shade(of: globe.radius, point, toward: over, softness: 0.16) }
                    // Fades out before the edge of the picture could cut it.
                    let edge = max(abs(Float(column) * 2 / Float(cells - 1) - 1), abs(Float(row) * 2 / Float(cells - 1) - 1))
                    out[row * cells + column] = (1 - light) * rise(1, 0.8, edge)
                }
            }
        }
        return softened(grid)
    }

    /// Takes the steps out of the grid, which would show along the shadow of a thin ring.
    private static func softened(_ grid: [Float]) -> [Float] {
        var across = grid, down = grid
        for row in 0..<cells {
            for column in 1..<(cells - 1) {
                let at = row * cells + column
                across[at] = grid[at - 1] * 0.27 + grid[at] * 0.46 + grid[at + 1] * 0.27
            }
        }
        for at in cells..<(cells * (cells - 1)) {
            down[at] = across[at - cells] * 0.27 + across[at] * 0.46 + across[at + cells] * 0.27
        }
        return down
    }

    @inline(__always) fileprivate static func shadow(_ grid: Bench<Float>, _ x: Float, _ y: Float, side: Int) -> Float {
        let step = Float(cells - 1) / Float(side)
        let u = min(max(x * step, 0), Float(cells) - 1.001), v = min(max(y * step, 0), Float(cells) - 1.001)
        let column = Int(u), row = Int(v), fu = u - Float(column), fv = v - Float(row), at = row * cells + column
        let top = mix(grid[at], grid[at + 1], fu), low = mix(grid[at + cells], grid[at + cells + 1], fu)
        return mix(top, low, fv) * 0.34
    }
}

/// Follows one ray into the scene and says what colour is there.
private struct Viewer: Sendable {
    let rig: Rig
    let arcs: Bench<Arc>
    let ground: Bench<Float>?
    let side: Int
    let pixel: Float

    /// `x` and `y` are in pixels from the top left. `mask` says which parts could be there.
    @inline(__always) func look(_ x: Float, _ y: Float, _ mask: UInt8) -> (V4, UInt8) {
        let middle = Float(side) / 2, wx = (x - middle) * pixel, wy = (middle - y) * pixel
        let hit = mask == 0 ? Hit() : rig.meet(wx, wy, mask: mask)
        let colour: V3
        switch hit.part {
        case -1:
            guard let ground else { return (.zero, 0) }
            return (V4(0, 0, 0, Workshop.shadow(ground, x, y, side: side)), 0)
        case Hit.globe:
            guard let globe = rig.globe else { return (.zero, 0) }
            colour = rig.colour(globe: hit, globe, arcs: arcs, pixel: pixel)
        case Hit.pin: colour = rig.colour(pin: hit)
        default: colour = rig.colour(ring: Int(hit.part), hit, x: wx, y: wy, pixel: pixel)
        }
        return (V4(Print.tone(colour), 1), hit.key)
    }
}

/// From light to numbers a screen understands.
enum Print {
    private static let steps = 2047
    /// Brightness from 0 to 16 as seen by film, which rolls off instead of clipping, then as sRGB. Spaced by
    /// square root, so that the dark end has the most steps.
    private static let curve = Bench((0...steps).map { step -> Float in
        let root = Float(step) / Float(steps) * 4, light = 1 - exp(-root * root * 1.3)
        return light <= 0.0031308 ? light * 12.92 : 1.055 * pow(light, 1 / 2.4) - 0.055
    })

    @inline(__always) static func tone(_ colour: V3) -> V3 {
        let place = simd_clamp(colour, .zero, V3(repeating: 15.9))
        let at = V3(place.x.squareRoot(), place.y.squareRoot(), place.z.squareRoot()) * (Float(steps) / 4)
        return V3(curve[Int(at.x)], curve[Int(at.y)], curve[Int(at.z)])
    }

    /// Premultiplied bytes, with half a step of noise so that slow gradients do not show as bands.
    @inline(__always) static func bytes(_ colour: V4, _ x: Int, _ y: Int) -> UInt32 {
        guard colour.w > 0 else { return 0 }
        var hash = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263)
        hash = (hash ^ (hash >> 13)) &* 1_274_126_177
        let noise = Float((hash ^ (hash >> 16)) & 255) / 255
        let alpha = min(colour.w, 1), c = simd_clamp(colour * 255 + noise, .zero, V4(repeating: alpha * 255 + 0.5))
        return UInt32(c.x) | UInt32(c.y) << 8 | UInt32(c.z) << 16 | UInt32(min(alpha * 255 + noise, 255)) << 24
    }
}
