import CoreGraphics
import Foundation

/// The arm that carries the needle, turned and milled from aluminium, seen from straight above.
///
/// It is drawn pointing down the picture, with the pivot at `Arm.pivot`. Every part is a simple solid,
/// so each pixel only has to ask which part is on top and which way its surface faces.
public struct Arm: Sendable {
    /// The size of the picture, in points, and where the pivot is in it.
    public static let size = CGSize(width: 96, height: 520)
    public static let pivot = CGPoint(x: 48, y: 84)
    /// From pivot to needle.
    public static let length = 380.0

    private let scale: Float
    private let isNight: Bool

    public init(scale: Double, hour: Studio.Hour) { (self.scale, isNight) = (Float(scale), hour == .night) }

    private struct Skin {
        var normal: SIMD3<Float>
        /// How much it reflects, and how sharply.
        var shine: Float
        var base: Float
        var grain: Float = 0
    }

    public func image() -> CGImage? { picture { surface($0) } }

    /// The same outline in solid black, to be blurred into a shadow.
    public func silhouette() -> CGImage? {
        picture { point in surface(point).map { (.zero, $0.alpha) } }
    }

    private func picture(_ shade: @Sendable (SIMD2<Float>) -> (colour: Colour, alpha: Float)?) -> CGImage? {
        let width = Int(Float(Self.size.width) * scale), height = Int(Float(Self.size.height) * scale)
        return Plate(width: width, height: height) { x, y in
            // Four looks at each pixel, so edges at any angle are smooth.
            var (sum, cover): (Colour, Float) = (.zero, 0)
            for tap in 0..<4 {
                let at = SIMD2(Float(x) + (tap % 2 == 0 ? 0.25 : 0.75), Float(y) + (tap < 2 ? 0.25 : 0.75)) / scale
                guard let part = shade(at) else { continue }
                sum += part.colour * part.alpha
                cover += part.alpha
            }
            guard cover > 0 else { return (.zero, 0) }
            return (sum / cover, cover / 4)
        }.image
    }

    private func surface(_ point: SIMD2<Float>) -> (colour: Colour, alpha: Float)? {
        let p = point - SIMD2(Float(Self.pivot.x), Float(Self.pivot.y))
        guard let skin = head(p) ?? bearing(p) ?? tube(p) ?? weight(p) ?? base(p) else { return nil }
        return (light(skin), 1)
    }

    /// A bright softbox to the upper left, a dim one to the right, and a dark room between them.
    private func light(_ skin: Skin) -> Colour {
        let n = skin.normal
        let bounce = SIMD3(2 * n.z * n.x, 2 * n.z * n.y, 2 * n.z * n.z - 1)
        let key = step(0.10, 0.62, dot(bounce, unit([-0.62, -0.50, 0.60])) - 0.24)
        let edge = step(0.55, 0.95, dot(bounce, unit([0.86, 0.10, 0.36])))
        let sky = 0.5 + 0.5 * bounce.z
        let room: Float = isNight ? 0.055 : 0.24
        let level = skin.base * (room + sky * room * 0.8) + skin.shine * (key * (isNight ? 0.62 : 0.86) + edge * (isNight ? 0.16 : 0.24))
        let grained = level * (1 + skin.grain)
        return Colour(grained * 0.985, grained * 0.995, grained * 1.01)
    }

    /// A round bar lying down the picture.
    private func bar(_ x: Float, _ radius: Float, shine: Float, base: Float) -> Skin? {
        let t = x / radius
        guard abs(t) < 1 else { return nil }
        return Skin(normal: [t, 0, (1 - t * t).squareRoot()], shine: shine, base: base)
    }

    private func tube(_ p: SIMD2<Float>) -> Skin? {
        guard p.y > -40, p.y < Float(Self.length) - 30 else { return nil }
        // Slightly thicker where it leaves the bearing, and a collar where the head is held.
        if p.y > Float(Self.length) - 46 { return bar(p.x, 4.6, shine: 0.55, base: 0.5) }
        if p.y > 18, p.y < 30 { return bar(p.x, 4.8, shine: 0.75, base: 0.7) }
        return bar(p.x, 3.1 - step(30, 340, p.y) * 0.5, shine: 0.92, base: 0.8)
    }

    /// The counterweight, with fine ribs round one end to grip.
    private func weight(_ p: SIMD2<Float>) -> Skin? {
        guard p.y > -76, p.y < -34 else { return nil }
        let isDial = p.y > -44
        guard var skin = bar(p.x, isDial ? 14.5 : 15.5, shine: 0.34, base: 0.34) else { return nil }
        let end = min(p.y + 76, -34 - p.y)
        if end < 1.6 { skin.normal = unit(skin.normal + [0, p.y < -55 ? -0.7 : 0.7, 0]) }
        if isDial { skin.grain = sin(asin(min(max(p.x / 14.5, -1), 1)) * 46) * 0.30 }
        if p.y > -45.2, p.y < -44 { skin.base *= 0.2; skin.shine *= 0.1 }
        return skin
    }

    /// The bearing on top of the pivot.
    private func bearing(_ p: SIMD2<Float>) -> Skin? {
        let r = (p * p).sum().squareRoot()
        guard r < 13 else { return nil }
        if r < 3.2 { return Skin(normal: unit([p.x * 0.10, p.y * 0.10, 1]), shine: 0.10, base: 0.22) }
        return turned(p, r, outer: 13, bevel: 2.0, shine: 0.62, base: 0.66)
    }

    /// The fixed collar it all stands on.
    private func base(_ p: SIMD2<Float>) -> Skin? {
        let r = (p * p).sum().squareRoot()
        guard r < 27 else { return nil }
        if r > 20, r < 21 { return Skin(normal: [0, 0, 1], shine: 0, base: 0.12) }
        return turned(p, r, outer: 27, bevel: 1.8, shine: 0.40, base: 0.42)
    }

    /// A flat face spun on a lathe: the fine rings throw the light into two opposite fans.
    private func turned(_ p: SIMD2<Float>, _ r: Float, outer: Float, bevel: Float, shine: Float, base: Float) -> Skin {
        let out = p / max(r, 0.01)
        if r > outer - bevel { return Skin(normal: unit([out.x * 0.75, out.y * 0.75, 0.7]), shine: shine, base: base) }
        let across = abs(-out.y * -0.64 + out.x * -0.77)
        return Skin(normal: [0, 0, 1], shine: shine * 0.2, base: base, grain: bell(across, 0.24) * 1.5 + (Noise.value(r * 5, 0, 5) - 0.5) * 0.12)
    }

    /// The head and the cartridge under it, turned a little so that it lies along the groove.
    private func head(_ p: SIMD2<Float>) -> Skin? {
        let from = SIMD2<Float>(0, Float(Self.length) - 40), turn: Float = 0.36
        let q = p - from, c = cos(turn), s = sin(turn)
        let u = SIMD2(q.x * c - q.y * s, q.x * s + q.y * c)
        // The finger lift: a thin bent wire off one side.
        if u.x > 7, u.x < 19, abs(u.y - 27 - (u.x - 7) * 0.12) < 1.1 {
            let t = (u.y - 27 - (u.x - 7) * 0.12) / 1.1
            return Skin(normal: unit([0.1, t, (1 - t * t).squareRoot()]), shine: 0.8, base: 0.6)
        }
        // A milled bar with its long edges broken.
        let half = SIMD2<Float>(7.2, 22), centre = SIMD2<Float>(0, 21), corner: Float = 2.4
        let d = SIMD2(abs(u.x - centre.x), abs(u.y - centre.y)) - half + corner
        let outside = SIMD2(max(d.x, 0), max(d.y, 0)), distance = (outside * outside).sum().squareRoot() + min(max(d.x, d.y), 0) - corner
        guard distance < 0 else { return nil }
        let slot = abs(u.x) < 1.0 && ((u.y > 12 && u.y < 18) || (u.y > 24 && u.y < 30))
        if slot { return Skin(normal: [0, 0, 1], shine: 0.0, base: 0.10) }
        if distance > -1.5 {
            var n = SIMD2<Float>(d.x > d.y ? (u.x < 0 ? -1 : 1) : 0, d.x > d.y ? 0 : (u.y < centre.y ? -1 : 1))
            n = SIMD2(n.x * c + n.y * s, -n.x * s + n.y * c)
            return Skin(normal: unit([n.x * 0.8, n.y * 0.8, 0.75]), shine: 0.7, base: 0.6)
        }
        return Skin(normal: [0, 0, 1], shine: 0.1, base: 0.30, grain: (Noise.value(u.x * 6, u.y * 0.3, 9) - 0.5) * 0.18)
    }
}
