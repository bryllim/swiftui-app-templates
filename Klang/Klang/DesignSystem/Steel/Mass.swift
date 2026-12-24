import SwiftUI

/// How the Mass is feeling. It has no face: it says everything with heat, light and the way it leans.
enum MassState: String, CaseIterable, Sendable {
    /// Nothing has happened yet. Bare steel, facing you.
    case cold
    /// Work has started. The core is an ember.
    case warming
    /// Full effort, or a finished session. The core is near white and the hub has started to glow.
    case hot
    /// After effort. The core has gone dull from the outside in, and the weight lies back.
    case resting
    /// Something broke. It leans off its axis, and light gets out through the split.
    case cracked

    var pose: MassPose {
        switch self {
        case .cold: MassPose(heat: 0, soak: 0, skin: 0, leanX: -0.08, leanY: -0.2, crack: 0, power: 0.92)
        case .warming: MassPose(heat: 0.6, soak: 0.16, skin: 0, leanX: 0.05, leanY: -0.17, crack: 0, power: 0.96)
        case .hot: MassPose(heat: 1, soak: 0.85, skin: 0, leanX: 0, leanY: -0.09, crack: 0, power: 0.8)
        case .resting: MassPose(heat: 0.4, soak: 0.2, skin: 1, leanX: -0.05, leanY: -0.44, crack: 0, power: 0.6)
        case .cracked: MassPose(heat: 0.34, soak: 0.05, skin: 0.3, leanX: 0.27, leanY: -0.2, crack: 1, power: 0.7)
        }
    }

    /// For VoiceOver, on the few screens where the Mass is more than decoration.
    var spoken: String {
        switch self {
        case .cold: "Cold"
        case .warming: "Warming up"
        case .hot: "Hot"
        case .resting: "Cooling"
        case .cracked: "Cracked"
        }
    }
}

/// Everything that can change about the Mass, as numbers, so any two states blend.
struct MassPose: Equatable, Sendable {
    /// Temperature of the core.
    var heat: Double
    /// How far the heat has soaked into the steel around it.
    var soak: Double
    /// Dark scale on the core. It forms at the edge first, which is what makes cooling look like cooling.
    var skin: Double
    var leanX: Double, leanY: Double
    var crack: Double
    /// How brightly the room is lit.
    var power: Double
}

extension MassPose: Animatable {
    typealias Pair = AnimatablePair
    var animatableData: Pair<Pair<Pair<Double, Double>, Pair<Double, Double>>, Pair<Pair<Double, Double>, Double>> {
        get { Pair(Pair(Pair(heat, soak), Pair(skin, crack)), Pair(Pair(leanX, leanY), power)) }
        set {
            (heat, soak) = (newValue.first.first.first, newValue.first.first.second)
            (skin, crack) = (newValue.first.second.first, newValue.first.second.second)
            (leanX, leanY) = (newValue.second.first.first, newValue.second.first.second)
            power = newValue.second.second
        }
    }
}

extension MassPose {
    static func between(_ from: MassPose, _ to: MassPose, share: Double) -> MassPose {
        var pose = from, step = to.animatableData
        step -= from.animatableData
        step.scale(by: share)
        pose.animatableData += step
        return pose
    }
}

/// The steel weight itself, for one instant. Holds no state and no clock.
struct MassDrawing {
    var pose: MassPose
    var studio: Studio
    /// Rotation about its own axis, in radians.
    var turn = 0.0
    var diameter: Double

    /// Below this, marks finer than a pixel are left out and the core is opened up, as a watchmaker would for a
    /// smaller movement.
    private var isSmall: Bool { diameter < 60 }

    private var bore: Double { isSmall ? 0.4 : 0.31 }
    /// The hole right through the middle.
    private var hole: Double { bore * 0.66 }

    private var profile: [Lathe.Band] {
        let hub = isSmall ? 0.62 : 0.5, floor = -0.05
        return [
            // A rounded rim, in five facets.
            .init(outer: 1, inner: 0.994, outerHeight: 0, innerHeight: 0.024),
            .init(outer: 0.994, inner: 0.982, outerHeight: 0.024, innerHeight: 0.044),
            .init(outer: 0.982, inner: 0.966, outerHeight: 0.044, innerHeight: 0.056),
            .init(outer: 0.966, inner: 0.948, outerHeight: 0.056, innerHeight: 0.06),
            .init(outer: 0.948, inner: 0.812, outerHeight: 0.06, innerHeight: 0.06, finish: .turned),
            .init(outer: 0.812, inner: 0.80, outerHeight: 0.06, innerHeight: 0.054),
            // Down into the web, and up again to the hub.
            .init(outer: 0.80, inner: 0.755, outerHeight: 0.054, innerHeight: floor, finish: .satin, albedo: 0.62),
            .init(outer: 0.755, inner: hub, outerHeight: floor, innerHeight: floor + 0.055, finish: .turned, albedo: 0.5),
            .init(outer: hub, inner: hub - 0.03, outerHeight: floor + 0.055, innerHeight: 0.055, finish: .satin, albedo: 0.85),
            .init(outer: hub - 0.03, inner: hub - 0.045, outerHeight: 0.055, innerHeight: 0.062),
            .init(outer: hub - 0.045, inner: bore + 0.045, outerHeight: 0.062, innerHeight: 0.062, finish: .turned, albedo: 0.82),
            .init(outer: bore + 0.045, inner: bore, outerHeight: 0.062, innerHeight: 0.01, albedo: 0.7),
            .init(outer: bore, inner: bore - 0.02, outerHeight: 0.01, innerHeight: -0.05, finish: .satin, albedo: 0.3)
        ]
    }

    /// Bands that need something done to them, by position in the profile.
    private enum Part { static let scale = 4, wall = 6, web = 7 }

    func draw(in context: inout GraphicsContext, center: CGPoint) {
        let radius = diameter / 2
        let lathe = Lathe(bands: profile, center: center, radius: radius, tilt: CGVector(dx: pose.leanX, dy: pose.leanY),
                          studio: studio, samples: isSmall ? 40 : 84)
        shadow(in: context, lathe: lathe)
        var body = context
        lathe.drawWall(in: &body, depth: 0.26, turn: turn, knurls: isSmall ? 0 : 132)
        let edge = lathe.disc(1, height: 0)
        lathe.drawFace(in: &body) { index, layer in detail(index, in: &layer, lathe: lathe) }
        if pose.crack > 0.01 { Fracture(amount: pose.crack, heat: pose.heat).draw(in: context, lathe: lathe, turn: turn, heights: profile) }
        bloom(in: context, lathe: lathe, edge: edge)
    }

    // MARK: Parts

    private func detail(_ index: Int, in context: inout GraphicsContext, lathe: Lathe) {
        let band = lathe.bands[index]
        if !isSmall, band.finish == .turned {
            lathe.drawGrooves(in: context, from: band.inner, to: band.outer, height: band.outerHeight,
                              strength: studio.isBright ? 0.07 : 0.06)
        }
        if index == Part.scale, !isSmall { engrave(in: context, lathe: lathe, height: band.outerHeight) }
        if index == Part.web { recessShade(in: context, lathe: lathe, band: band) }
        if index >= Part.wall { soak(in: context, lathe: lathe, height: band.outerHeight, faces: band.lean < -0.2 ? 1.5 : 0.6) }
        if index == lathe.bands.count - 1 { core(in: &context, lathe: lathe) }
    }

    /// The rim stands proud of the web, so on the lit side it throws a shadow down into it.
    private func recessShade(in context: GraphicsContext, lathe: Lathe, band: Lathe.Band) {
        var layer = context
        layer.addFilter(.blur(radius: lathe.radius * 0.045))
        let slip = 0.075 * lathe.radius
        var ring = Path(ellipseIn: CGRect(x: -1.3, y: -1.3, width: 2.6, height: 2.6)).applying(lathe.transform(height: band.outerHeight))
        ring.addPath(lathe.disc(band.outer * 0.99, height: band.outerHeight).applying(
            CGAffineTransform(translationX: -studio.lightX * slip, y: -studio.lightY * slip)))
        layer.fill(ring, with: .color(.black.opacity(studio.isBright ? 0.3 : 0.75)), style: FillStyle(eoFill: true))
    }

    /// A measured scale cut into the outer land. It shows the turn, and says instrument rather than gym.
    private func engrave(in context: GraphicsContext, lathe: Lathe, height: Double) {
        let count = 100
        var fine = Path(), long = Path()
        for index in 0..<count {
            let angle = turn + Double(index) / Double(count) * 2 * .pi
            let isLong = index % 10 == 0
            let from = isLong ? 0.85 : 0.872
            let ends = [from, 0.915].map { CGPoint(x: cos(angle) * $0, y: sin(angle) * $0).applying(lathe.transform(height: height)) }
            if isLong { long.addLines(ends) } else { fine.addLines(ends) }
        }
        let width = max(lathe.radius * 0.0075, 0.5)
        let lip = CGAffineTransform(translationX: -studio.lightX * width * 0.8, y: -studio.lightY * width * 0.8)
        for (path, scale) in [(fine, 0.8), (long, 1.25)] {
            context.stroke(path.applying(lip), with: .color(.white.opacity(studio.isBright ? 0.7 : 0.2)), lineWidth: width * scale)
            context.stroke(path, with: .color(.black.opacity(studio.isBright ? 0.62 : 0.85)), lineWidth: width * scale)
        }
    }

    /// Heat that has left the core: glow in the metal next to it, and light falling on whatever faces it.
    private func soak(in context: GraphicsContext, lathe: Lathe, height: Double, faces: Double) {
        guard pose.heat > 0.02 else { return }
        let reach = bore + 0.14 + pose.soak * 0.4
        let level = pose.heat * (1 - pose.skin * 0.45)
        let strength = (0.3 + pose.soak * 0.5) * faces * level
        let start = bore * 0.9 / reach
        // Thin red over pale metal is pink and thin white is tan, so on aluminium the heat stays a clear orange.
        let low = studio.isBright ? 0.58 : 0.5, rise = studio.isBright ? 0.13 : 0.14 + 0.32 * pose.soak
        func falloff(_ scale: Double) -> GraphicsContext.Shading {
            .radialGradient(Gradient(stops: (0...8).map { step in
                let share = Double(step) / 8, fade = pow(1 - share, 2.7)
                return .init(color: Heat.color(level * (low + rise * fade)).opacity(min(strength * fade * scale, 1)),
                             location: start + (1 - start) * share)
            }), center: .zero, startRadius: 0, endRadius: reach)
        }
        let area = Path(ellipseIn: CGRect(x: -reach, y: -reach, width: reach * 2, height: reach * 2))
        var layer = context
        layer.concatenate(lathe.transform(height: height))
        // Reflected first: orange light on grey metal is the grey multiplied, not the grey plus orange, which
        // comes out pink. Then what the metal gives off by itself.
        layer.blendMode = .multiply
        layer.fill(area, with: falloff(studio.isBright ? 0.9 : 1.6))
        layer.blendMode = studio.isBright ? .normal : .plusLighter
        layer.fill(area, with: falloff(studio.isBright ? 0.8 : 0.68))
    }

    /// The sleeve that lines the bore. It is what heats up. Through it is a hole, and the room behind.
    private func core(in context: inout GraphicsContext, lathe: Lathe) {
        let height = -0.05, size = bore - 0.02
        context.clip(to: lathe.disc(bore - 0.004, height: 0))
        // Unlit, it is still a piece of steel, down in the dark.
        var steel = context
        steel.concatenate(lathe.transform(height: height))
        let face = Path(ellipseIn: CGRect(x: -bore, y: -bore, width: bore * 2, height: bore * 2))
        steel.fill(face, with: .conicGradient(lathe.gradient(lean: 0, finish: .turned, albedo: 0.45), center: .zero))
        let level = pose.heat
        if level > 0.004 {
            let stops: [Gradient.Stop] = (0...14).map { step in
                let share = Double(step) / 14
                // It loses heat where it touches the plate and where air passes through the hole. Skin closes in
                // from both edges.
                let middle = abs(share - 0.42) / 0.58
                let loss = 0.42 * pow(middle, 1.8) + pose.skin * pow(middle, 1.2) * 0.62
                return .init(color: Heat.color(level * (1.14 - loss)), location: (hole + (size - hole) * share) / size)
            }
            steel.fill(face, with: .radialGradient(Gradient(stops: stops), center: .zero, startRadius: 0, endRadius: size))
            // Even glowing metal catches the softbox a little, which keeps it a solid thing and not a lamp.
            var sheen = steel
            sheen.blendMode = .plusLighter
            sheen.opacity = 0.34 * (1 - level * 0.75)
            sheen.fill(face, with: .conicGradient(lathe.gradient(lean: 0, finish: .turned, albedo: 0.4), center: .zero))
        }
        if !isSmall { lathe.drawGrooves(in: context, from: hole + 0.01, to: size, height: height, strength: 0.16) }
        innerShade(in: context, lathe: lathe, size: size, height: height, strength: 0.75 * (1 - level * 0.8))
        through(in: context, lathe: lathe, height: height)
    }

    /// The hole. Its far wall glows with the sleeve; past that there is nothing to reflect.
    private func through(in context: GraphicsContext, lathe: Lathe, height: Double) {
        let depth = 0.16
        var layer = context
        layer.clip(to: lathe.disc(hole, height: height))
        layer.fill(lathe.disc(hole * 1.2, height: height), with: .color(Heat.color(pose.heat * 0.62).opacity(min(pose.heat * 2, 1))))
        let far = lathe.disc(hole * 0.97, height: height - depth)
        layer.fill(lathe.disc(hole * 1.2, height: height), with: .color(.black.opacity(0.55 - 0.3 * pose.heat)))
        layer.fill(far, with: .color(studio.isBright ? Color(.sRGB, red: 0.16, green: 0.165, blue: 0.175) : Color(.sRGB, red: 0.02, green: 0.021, blue: 0.024)))
        // A bright edge where the sleeve meets the hole.
        context.stroke(lathe.disc(hole + 0.004, height: height),
                       with: .color(pose.heat > 0.02 ? Heat.color(min(pose.heat + 0.2, 1)).opacity(0.8) : studio.color(0.5)),
                       lineWidth: max(lathe.radius * 0.007, 0.4))
    }

    private func innerShade(in context: GraphicsContext, lathe: Lathe, size: Double, height: Double, strength: Double) {
        guard strength > 0.01 else { return }
        var layer = context
        layer.addFilter(.blur(radius: lathe.radius * 0.05))
        let slip = lathe.radius * 0.07
        var ring = Path(ellipseIn: CGRect(x: -0.6, y: -0.6, width: 1.2, height: 1.2)).applying(lathe.transform(height: height))
        ring.addPath(lathe.disc(size * 0.93, height: height).applying(
            CGAffineTransform(translationX: -studio.lightX * slip, y: -studio.lightY * slip)))
        layer.fill(ring, with: .color(.black.opacity(strength)), style: FillStyle(eoFill: true))
    }

    /// Light in the air around a hot core.
    private func bloom(in context: GraphicsContext, lathe: Lathe, edge: Path) {
        guard pose.heat > 0.05 else { return }
        var layer = context
        layer.blendMode = studio.isBright ? .normal : .plusLighter
        let middle = CGPoint.zero.applying(lathe.transform(height: 0))
        let level = pose.heat * (1 - pose.skin * 0.6)
        let reach = lathe.radius * (0.55 + 0.75 * level)
        let peak = (studio.isBright ? 0.24 : 0.3) * level * level
        layer.fill(Path(ellipseIn: CGRect(x: middle.x - reach, y: middle.y - reach, width: reach * 2, height: reach * 2)),
                   with: .radialGradient(Gradient(stops: [
                    .init(color: Heat.color(0.72 * level).opacity(peak), location: 0),
                    .init(color: Heat.color(0.62 * level).opacity(peak * 0.5), location: 0.3),
                    .init(color: Heat.color(0.45 * level).opacity(peak * 0.14), location: 0.62),
                    .init(color: Heat.color(0.4 * level).opacity(0), location: 1)
                   ]), center: middle, startRadius: 0, endRadius: reach))
    }

    private func shadow(in context: GraphicsContext, lathe: Lathe) {
        var layer = context
        let drop = lathe.radius * (studio.isBright ? 0.2 : 0.12)
        layer.addFilter(.blur(radius: lathe.radius * (studio.isBright ? 0.13 : 0.1)))
        let offset = CGAffineTransform(translationX: -studio.lightX * drop, y: -studio.lightY * drop + lathe.radius * 0.05)
        layer.fill(lathe.disc(0.94, height: -0.2).applying(offset), with: .color(.black.opacity(studio.isBright ? 0.34 : 0.6)))
    }
}

/// A split running from the bore to the rim. The gap is dark, its lit edge catches the room, and what heat is left
/// shows deep inside it.
struct Fracture {
    let amount: Double
    let heat: Double

    /// Broken by repeatedly nudging midpoints, which is roughly how steel lets go. Seeded, so it never changes.
    private static func broken(from: (Double, Double), to: (Double, Double), wander: Double, seed: UInt64) -> [(radius: Double, angle: Double)] {
        var knots = [from, to], seed = seed, wander = wander
        for _ in 0..<5 {
            var next: [(Double, Double)] = []
            for (left, right) in zip(knots, knots.dropFirst()) {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                let random = Double(seed >> 40) / Double(1 << 24) - 0.5
                next += [left, ((left.0 + right.0) / 2, (left.1 + right.1) / 2 + random * wander)]
            }
            knots = next + [to]
            wander *= 0.52
        }
        return knots.map { (radius: $0.0, angle: $0.1) }
    }

    private static let main = broken(from: (0.36, 0), to: (1, 0.3), wander: 0.34, seed: 11)
    private static let branch = broken(from: main[14], to: (0.8, -0.12), wander: 0.2, seed: 5)
    private static let start = -1.15

    func draw(in context: GraphicsContext, lathe: Lathe, turn: Double, heights: [Lathe.Band]) {
        func height(_ radius: Double) -> Double {
            heights.first { radius <= $0.outer && radius >= $0.inner }?.outerHeight ?? 0
        }
        func place(_ knot: (radius: Double, angle: Double), _ side: Double) -> CGPoint {
            let angle = Self.start + knot.angle + side / max(knot.radius, 0.2)
            return CGPoint(x: cos(angle) * knot.radius, y: sin(angle) * knot.radius).applying(lathe.transform(height: height(knot.radius)))
        }
        func gap(_ knots: [(radius: Double, angle: Double)], width: (Double) -> Double) -> Path {
            let count = Double(knots.count - 1)
            let sides = knots.enumerated().map { ($0.element, width(Double($0.offset) / count)) }
            var path = Path()
            path.addLines(sides.map { place($0.0, $0.1) } + sides.reversed().map { place($0.0, -$0.1) })
            path.closeSubpath()
            return path
        }
        var split = gap(Self.main) { (0.0028 + 0.0062 * $0) * amount }
        split.addPath(gap(Self.branch) { (0.0034 * (1 - $0) + 0.0005) * amount })
        let hair = max(lathe.radius * 0.008, 0.4)
        var layer = context
        layer.opacity = amount
        let studio = lathe.studio
        layer.fill(split.applying(CGAffineTransform(translationX: -studio.lightX * hair, y: -studio.lightY * hair)),
                   with: .color(.white.opacity(studio.isBright ? 0.8 : 0.42)))
        layer.fill(split, with: .color(.black))
        var glow = layer
        if !studio.isBright { glow.blendMode = .plusLighter }
        let middle = CGPoint.zero.applying(lathe.transform(height: 0))
        let light = Gradient(stops: [
            .init(color: Heat.color(0.92), location: 0.26), .init(color: Heat.color(0.66), location: 0.5),
            .init(color: Heat.color(0.46), location: 0.78), .init(color: Heat.color(0.24), location: 1)
        ])
        let shading = GraphicsContext.Shading.radialGradient(light, center: middle, startRadius: 0, endRadius: lathe.radius)
        var halo = glow
        halo.addFilter(.blur(radius: lathe.radius * 0.035))
        halo.opacity = amount * 0.8
        halo.stroke(split, with: shading, lineWidth: lathe.radius * 0.022)
        glow.fill(split, with: shading)
    }
}
