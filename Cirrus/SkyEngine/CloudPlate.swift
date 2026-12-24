import Foundation
import simd

/// One finished cloud with no colour of its own: how solid it is at each pixel, and how much of each light
/// reaches the eye from there. It works like a photographic plate that can be printed under any sky.
public final class CloudPlate: Sendable {
    /// The patch of the cloud's own space the picture covers.
    static let wide: Float = 3.0
    static let high: Float = 1.9

    static func height(for width: Int) -> Int { Int(Float(width) * high / wide) }

    public let kind: CloudKind
    public let width: Int
    public let height: Int
    /// Whether the last map is lightning.
    let isLit: Bool
    /// Every map end to end: opacity, light from above, light from below, one for each of `Lamp.keys`, and lightning.
    /// One block, because a cloud is copied, stored and let go as a whole.
    let maps: Store<UInt8>

    static let above = 1, below = 2, firstSun = 3
    static func planes(isLit: Bool) -> Int { firstSun + Lamp.keys.count + (isLit ? 1 : 0) }

    init(kind: CloudKind, width: Int, height: Int, maps: Store<UInt8>, isLit: Bool) {
        self.kind = kind
        self.width = width
        self.height = height
        self.maps = maps
        self.isLit = isLit
    }

    func map(_ plane: Int) -> UnsafeMutablePointer<UInt8> { maps.at + plane * width * height }
    var alpha: UnsafeMutablePointer<UInt8> { map(0) }
    /// Lightning, or nil for a cloud that has none.
    var glow: UnsafeMutablePointer<UInt8>? { isLit ? map(Self.firstSun + Lamp.keys.count) : nil }

    public enum Finish: Sendable {
        /// Small and rough, ready in a few hundredths of a second.
        case quick
        case full

        var width: Int { self == .quick ? 240 : 720 }
        var cell: Float { self == .quick ? 0.030 : 0.0112 }
    }

    /// Makes a cloud on the processor: seconds of work, so call it off the main thread. `CloudPress` does the same on
    /// the graphics chip and is used wherever there is one.
    static func make(_ kind: CloudKind, finish: Finish, evolved: Float = 0) -> CloudPlate {
        let form = CloudForm.make(kind)
        let volume = CloudVolume(form: form, cell: finish.cell, evolved: evolved)
        let bake = CloudBake(form: form, volume: volume, width: finish.width), pixels = bake.width * bake.height
        let maps = Store<UInt8>(pixels * planes(isLit: !form.sparks.isEmpty), 0)
        func put(_ map: [UInt8], _ plane: Int) { map.withUnsafeBufferPointer { if let p = $0.baseAddress { (maps.at + plane * pixels).update(from: p, count: $0.count) } } }
        put(bake.opacity(), 0)
        put(bake.patch(CloudBake.sky), above)
        put(bake.patch(CloudBake.ground), below)
        for (i, lamp) in Lamp.keys.enumerated() { put(bake.sun(lamp), firstSun + i) }
        put(bake.glow(), firstSun + Lamp.keys.count)
        return CloudPlate(kind: kind, width: bake.width, height: bake.height, maps: maps, isLit: !form.sparks.isEmpty)
    }

    /// Light is stored as its square root, which spends the 256 steps where the eye can see them. 2 is the most.
    @inline(__always) static func pack(_ v: Float) -> UInt8 { UInt8(min(max((v / 2).squareRoot() * 255 + 0.5, 0), 255)) }
    static let unpack: [Float] = (0..<256).map { let v = Float($0) / 255; return v * v * 2 }

    public var bytes: Int { maps.count }

    /// A sketch stretched to the size of a finished cloud, so the two can share a picture while the weather changes.
    func enlarged() -> CloudPlate {
        let w = Finish.full.width, h = Self.height(for: w), planes = Self.planes(isLit: isLit), out = Store<UInt8>(w * h * planes, 0)
        Parallel.runs(h * planes, of: 57) { band in
            for line in band {
                let plane = line / h, row = line % h, p = self.map(plane), to = out.at + line * w
                let y = min(max((Float(row) + 0.5) * Float(self.height) / Float(h) - 0.5, 0), Float(self.height) - 1.001), j = Int(y), fy = y - Float(j)
                for column in 0..<w {
                    let x = min(max((Float(column) + 0.5) * Float(self.width) / Float(w) - 0.5, 0), Float(self.width) - 1.001), i = Int(x), fx = x - Float(i)
                    let o = j * self.width + i
                    let a = Float(p[o]) * (1 - fx) + Float(p[o + 1]) * fx, b = Float(p[o + self.width]) * (1 - fx) + Float(p[o + self.width + 1]) * fx
                    to[column] = UInt8(a * (1 - fy) + b * fy + 0.5)
                }
            }
        }
        return CloudPlate(kind: kind, width: w, height: h, maps: out, isLit: isLit)
    }
}
