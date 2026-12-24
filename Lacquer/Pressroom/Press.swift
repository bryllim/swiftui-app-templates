import CoreGraphics
import Foundation

/// Works out the pictures a record is put together from.
///
/// A photograph of something you can see through cannot be one flat picture, because what is behind it
/// changes. So a record is three, laid over whatever is there:
/// - `resin` multiplies: what is left of the light that comes through from behind.
/// - `glow` adds: light travelling inside the resin.
/// - `gleam` adds: light reflected off the top. It stays where it is while the record turns under it.
public struct Press: Sendable {
    private let pressing: Pressing
    private let studio: Studio
    private let radius: Int
    private let rings: Rings
    /// How far the record has bent, 0 for flat. A bent record is no longer round, and its reflections break up.
    private let warp: Float

    /// `radius` is in pixels.
    public init(_ pressing: Pressing, studio: Studio, radius: Int, warp: Float = 0) {
        (self.pressing, self.studio, self.radius) = (pressing, studio, max(radius, 8))
        self.warp = warp
        rings = Rings(pressing.cut, radius: max(radius, 8), seed: pressing.seed)
    }

    private var side: Int { radius * 2 + 2 }

    /// A pixel as a place on the record: position, distance from the spindle, and how much of the pixel is covered.
    @inline(__always) private func place(_ x: Int, _ y: Int) -> (p: SIMD2<Float>, r: Float, cover: Float) {
        let scale = Float(radius)
        var p = SIMD2(Float(x) + 0.5 - scale - 1, Float(y) + 0.5 - scale - 1) / scale
        if warp > 0 { p *= 1 + warp * (0.055 + bend(p).lift * 0.055) }
        let r = (p * p).sum().squareRoot()
        return (p, r, clamp((1 - r) * scale + 0.5) * clamp((r - Disc.hole) * scale + 0.5))
    }

    /// How far a bent record stands off the flat at a point, and which way it leans there.
    @inline(__always) private func bend(_ p: SIMD2<Float>) -> (lift: Float, lean: SIMD2<Float>) {
        let r2 = (p * p).sum(), twist = atan2(p.y, p.x) * 2 + 0.7
        let lift = sin(twist) * r2, turn = cos(twist) * 2
        // Along the radius it steepens; round the circle it rolls.
        return (lift, SIMD2(2 * p.x * sin(twist) - p.y * turn, 2 * p.y * sin(twist) + p.x * turn))
    }

    // MARK: Resin

    /// The colour of the resin at a point, as light let through once.
    @inline(__always) func tint(_ p: SIMD2<Float>) -> Colour {
        let seed = pressing.seed
        switch pressing.pattern {
        case .plain:
            return pressing.tint
        case .marbled:
            // Two pucks pressed together. The melt runs outwards and folds over itself, so the noise is
            // bent by other noise, twice, and stretched along the way it ran.
            let bend = SIMD2(Noise.cloud(p.x * 1.1 + 3, p.y * 1.1 + 7, seed), Noise.cloud(p.x * 1.1 + 13, p.y * 1.1 + 1, seed &+ 3)) - 0.5
            let q = p * 1.25 + bend * 2.6
            let fold = SIMD2(Noise.cloud(q.x + 5, q.y + 2, seed &+ 7), Noise.cloud(q.x + 9, q.y + 17, seed &+ 8)) - 0.5
            let wisp = Noise.cloud(q.x * 0.9 + fold.x * 3.4 + 4, q.y * 0.9 + fold.y * 3.4 + 6, seed &+ 9)
            let ribbon = 0.5 + 0.5 * sin(wisp * 19)
            return blend(step(0.05, 0.95, ribbon))
        case .halves:
            let wander = (Noise.cloud(p.x * 1.7 + 5, p.y * 1.7 + 5, seed) - 0.5) * 0.34
            let wisps = (Noise.cloud(p.x * 2.4 + 9, p.y * 9 + 3, seed &+ 4) - 0.5) * 0.30
            return blend(step(-0.11, 0.11, p.x + wander + wisps))
        }
    }

    /// Pigments mix the way filters do, by multiplying, so the join between two is darker than either looks alone.
    @inline(__always) private func blend(_ amount: Float) -> Colour {
        let one = simdMax(pressing.tint, 0.004), two = simdMax(pressing.second ?? pressing.tint, 0.004)
        return Colour(one.x * pow(two.x / one.x, amount), one.y * pow(two.y / one.y, amount), one.z * pow(two.z / one.z, amount))
    }

    /// How thick the resin is to light, around 1. Pigment never spreads perfectly evenly.
    @inline(__always) private func depth(_ p: SIMD2<Float>, _ r: Float) -> Float {
        let cloud = Noise.cloud(p.x * 2.6 + 20, p.y * 2.6 + 20, pressing.seed &+ 5) - 0.5
        let bead = step(0.972, 0.992, r)
        return 1 + cloud * 0.26 + step(0.62, 1, r) * 0.22 + bead * 0.5
    }

    public func resin() -> CGImage? {
        Plate(width: side, height: side) { x, y in
            let (p, r, cover) = place(x, y)
            guard cover > 0 else { return (.zero, 0) }
            return (through(p, r), cover)
        }.image
    }

    /// Light let through, with the grooves throwing part of it aside.
    @inline(__always) private func through(_ p: SIMD2<Float>, _ r: Float) -> Colour {
        let ring = rings.at(r)
        let thickness = depth(p, r) + ring.groove * (0.05 + 0.42 * ring.tone)
        var colour = raise(simdMax(tint(p), 0.0015), thickness)
        colour *= 1 - ring.groove * 0.20 * ring.tone
        // The very edge gathers light from the whole disc and lets it out in one bright line.
        let edge = bell((r - 0.9965) / 0.0035, 1)
        colour = mix(colour, raise(simdMax(tint(p), 0.0015), 0.45), edge * 0.7)
        return colour
    }

    // MARK: Glow

    /// The resin lit from within. Shaded evenly; `lampShade` says where the lamp falls.
    public func glow() -> CGImage? {
        Plate(width: side, height: side) { x, y in
            let (p, r, cover) = place(x, y)
            guard cover > 0 else { return (.zero, 0) }
            return (held(p, r, rings.at(r)), cover)
        }.image
    }

    @inline(__always) private func held(_ p: SIMD2<Float>, _ r: Float, _ ring: (groove: Float, tone: Float, drag: Float)) -> Colour {
        let colour = raise(simdMax(tint(p), 0.0015), 0.62 + depth(p, r) * 0.30 + ring.groove * ring.tone * 0.22)
        // Grooves are what throws light towards the camera. Smooth resin mostly lets it go past.
        let light = 0.72 - ring.groove * (0.20 + (ring.tone - 1) * 0.16)
        let edge = bell((r - 0.9955) / 0.004, 1)
        return colour * ((light + edge * 0.9) * pressing.body)
    }

    /// Two lights as they look when a screen adds their encoded values together.
    @inline(__always) private static func onScreen(_ a: Colour, _ b: Colour) -> Colour {
        raise(raise(simdMax(a, 0), 1 / 2.2) + raise(simdMax(b, 0), 1 / 2.2), 2.2)
    }

    /// How much of the lamp reaches a point on the record from behind, at night. The view that turns the glow applies the same fall-off.
    @inline(__always) static func lampShade(_ p: SIMD2<Float>) -> Float {
        let q = (p - SIMD2(Float(lampCentre.x), Float(lampCentre.y))) / Float(lampReach)
        return 0.10 + 0.80 * exp(-(q * q).sum())
    }

    /// Where the lamp stands behind the record and how far its light spreads, in record radii.
    public static let lampCentre = (x: -0.25, y: -0.30)
    public static let lampReach = 0.78

    // MARK: Gleam

    /// Everything that is added to a record standing still: at night, the glow and the gleam in one picture.
    public func standing() -> CGImage? { reflection(withGlow: studio.hour == .night) }

    public func gleam() -> CGImage? { reflection(withGlow: false) }

    private func reflection(withGlow: Bool) -> CGImage? {
        let lamps = studio.lamps, eye = studio.eye, away = studio.away
        let tint = pressing.pattern == .plain ? pressing.tint : mix(pressing.tint, pressing.second ?? pressing.tint, 0.5)
        // By day pale resin is already nearly as bright as the lamp, so the same shine would only burn it white.
        let headroom: Float = studio.hour == .day ? 1 - 0.78 * step(0.15, 0.80, dot(tint, [0.2126, 0.7152, 0.0722])) : 1
        return Plate(width: side, height: side) { x, y in
            let (p, r, cover) = place(x, y)
            guard cover > 0 else { return (.zero, 0) }
            let ring = rings.at(r)
            let out = SIMD3(p.x / max(r, 1e-4), p.y / max(r, 1e-4), 0)
            let along = SIMD3(-out.y, out.x, 0)
            let at = SIMD3(p.x, p.y, 0), view = unit(eye - at)
            let lean = warp > 0 ? bend(p).lean : .zero
            var light = Colour.zero
            for lamp in lamps {
                let toLamp = unit(lamp.place - at)
                let flat = unit(toLamp + view)
                var half = flat
                if warp > 0 { half = unit(flat - SIMD3(lean.x, lean.y, 0) * (warp * 0.22)) }
                // Grooves run along `along`, so they only shine where that direction is square to the half vector.
                // Across the groove the walls face every way, and the shine spreads.
                let across = dot(half, along) + ring.drag * 0.32, slope = dot(half, out)
                let sheen = (bell(across, lamp.spread) + 0.12 * bell(across, lamp.spread * 2.4)) * bell(slope, 0.62)
                // Groove spacing is close to the wavelength of light a few times over, so the shine breaks into faint colour.
                let phase = slope * 21 + ring.drag * 6
                let spectrum = Colour(0.5 + 0.5 * cos(phase), 0.5 + 0.5 * cos(phase - 2.09), 0.5 + 0.5 * cos(phase - 4.19))
                let hue = mix(Colour(repeating: 1), spectrum * 1.5, 0.16)
                light += lamp.colour * hue * sheen * ring.groove * ring.tone
                // Smooth resin is a mirror: it shows the softbox itself, if the angle is right.
                let mirror = bell(half.x, 0.10 + lamp.spread * 0.6) * bell(half.y, 0.13 + lamp.spread * 0.6)
                // Bent, it shows only scraps of it.
                light += lamp.colour * mirror * (0.5 + 0.9 * (1 - ring.groove)) * (1 - warp * 0.75)
                // The rounded rim.
                let turn = step(0.978, 1, r) * 1.45
                let normal = SIMD3(out.x * sin(turn), out.y * sin(turn), cos(turn))
                let rim = step(0.978, 0.986, r)
                light += lamp.colour * rim * (pow(clamp(dot(normal, flat)), 60) * 3.0 + pow(clamp(dot(normal, flat)), 9) * 0.35)
            }
            // A last trace of everything else in the room.
            light += Colour(repeating: 0.0012) * ring.tone
            // The far rim, where light that entered by the lamp comes out again in the record's own colour.
            let exit = clamp(p.x * away.x + p.y * away.y) * bell((r - 0.994) / 0.006, 1)
            light += raise(simdMax(tint, 0.01), 0.5) * exit * (studio.hour == .day ? 0.45 : 0.30 + 0.45 * pressing.body)
            light *= headroom
            // Added as the screen will add them, which is not the same as adding light.
            if withGlow { light = Self.onScreen(held(p, r, ring) * Self.lampShade(p) * Self.lampShade(p), light) }
            return (light, cover)
        }.image
    }

    // MARK: Pool

    /// What the light is left with once it has been through the record and landed on whatever is beneath:
    /// the record's own shadow, which is coloured. The picture is `Press.poolSpread` times as wide as the record.
    ///
    /// A record that stands touches its own light, so that is sharp enough to have an edge, with a bright line where the rim
    /// works as a lens. One that lies on a deck is held above it, and its light arrives with no edge at all: it only gets
    /// weaker the further out it goes.
    public func pool(softness: Float) -> CGImage? {
        let side = Int(Float(radius) * 2 * Press.poolSpread), middle = Float(side) / 2, isLying = studio.view == .deck
        // Paper stops the light, but by day the room fills most of the shadow in again.
        let shade = Colour(repeating: studio.hour == .day ? 0.40 : 0.03)
        return Plate(width: side, height: side) { x, y in
            let p = SIMD2(Float(x) + 0.5 - middle, Float(y) + 0.5 - middle) / Float(radius)
            let r = (p * p).sum().squareRoot()
            let inside = isLying ? pow(1 - step(0.70, Press.poolSpread * 0.985, r), 1.7) : 1 - step(1 - softness, 1 + softness, r)
            guard inside > 0.002 else { return (.zero, 0) }
            let deep = min(r, 0.999)
            let colour = raise(simdMax(blurred(p * (deep / max(r, 1e-4)), softness), 0.004), 1.06 + 0.18 * step(0.5, 1, deep))
            let paper = 1 - step(Disc.label - softness, Disc.label + softness, r)
            let lens = isLying ? 0 : bell((r - (1 - softness * 0.55)) / (0.006 + softness * 0.30), 1)
            let lit = mix(colour, raise(simdMax(tint(p), 0.01), 0.5), lens * 0.60)
            return (mix(lit, shade, paper * (isLying ? 0.8 : 1)), inside)
        }.image
    }

    public static let poolSpread: Float = 1.7

    /// The pattern as it arrives on the plinth, out of focus.
    @inline(__always) private func blurred(_ p: SIMD2<Float>, _ softness: Float) -> Colour {
        guard pressing.pattern != .plain else { return pressing.tint }
        var sum = Colour.zero
        for tap in 0..<9 {
            let angle = Float(tap) * 2.4, reach = (Float(tap) / 9).squareRoot() * softness * 1.6
            sum += tint(p + SIMD2(cos(angle), sin(angle)) * reach)
        }
        return sum / 9
    }
}

@inline(__always) func simdMax(_ a: Colour, _ floor: Float) -> Colour { a.max(Colour(repeating: floor)) }

private extension SIMD3 where Scalar == Float {
    @inline(__always) func max(_ other: Self) -> Self { pointwiseMax(self, other) }
}
