import SwiftUI

/// One light: a matte sphere when it is out, opal glass with a light inside when it is on, and
/// everything in between. The whole app is made of these.
///
/// It is `Animatable` because its layers are all worked out from the same few numbers.
/// Left to themselves they would each interpolate separately and come apart mid-way.
///
/// This is the live version, redrawn on every frame of a change. A disc at rest is a
/// `SettledDisc`, which costs next to nothing to move.
struct LightDisc: View, Animatable {
    enum Filling: String, Hashable, Sendable {
        /// Light spreads out from `focus`, as it does under a finger.
        case flood
        /// Light crosses the face the way the moon fills.
        case phase
    }

    var diameter: CGFloat
    var warmth: Double
    /// 0 is out, 1 is fully lit.
    var level: Double
    var filling = Filling.flood
    /// Where on the face the light is centred.
    var focus = UnitPoint.center
    /// A brief excess of brightness as a light catches.
    var flare: Double = 0

    @Environment(\.palette) private var palette

    typealias Focus = AnimatablePair<CGFloat, CGFloat>
    typealias Light = AnimatablePair<Double, Double>
    typealias Size = AnimatablePair<CGFloat, Double>

    nonisolated var animatableData: AnimatablePair<AnimatablePair<Light, Focus>, Size> {
        get { .init(.init(.init(level, flare), .init(focus.x, focus.y)), .init(diameter, warmth)) }
        set {
            (level, flare) = (newValue.first.first.first, newValue.first.first.second)
            focus = UnitPoint(x: newValue.first.second.first, y: newValue.first.second.second)
            (diameter, warmth) = (newValue.second.first, newValue.second.second)
        }
    }

    var body: some View {
        ZStack {
            DiscSurround(diameter: diameter, warmth: warmth, level: level, filling: filling, focus: focus, flare: flare)
            DiscFace(diameter: diameter, warmth: warmth, level: level, filling: filling, focus: focus, flare: flare)
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}

/// Which side the light is on. In the middle there is no side, and everything that
/// depends on one evens out instead of flicking round as a finger crosses.
private struct LightSide {
    /// An angle from three o'clock.
    var angle: Double
    /// 1 when the light is dead centre, 0 once it is clearly to one side.
    var centred: Double

    init(filling: LightDisc.Filling, focus: UnitPoint) {
        guard filling == .flood else {
            (angle, centred) = (0, 0)
            return
        }
        let offset = CGVector(dx: focus.x - 0.5, dy: focus.y - 0.5)
        let distance = hypot(offset.dx, offset.dy)
        angle = distance > 0.001 ? atan2(offset.dy, offset.dx) : -.pi / 2
        centred = 1 - min(distance / 0.16, 1)
    }
}

/// What a disc does to the space around it: the light it throws, or the shadow it casts.
struct DiscSurround: View {
    var diameter: CGFloat
    var warmth: Double
    var level: Double
    var filling: LightDisc.Filling
    var focus = UnitPoint.center
    var flare: Double = 0

    @Environment(\.palette) private var palette

    /// The room it needs, in diameters.
    static let spread: CGFloat = 3.2

    var body: some View {
        let lit = min(max(level, 0), 1)
        ZStack {
            if !palette.isDark, lit < 1 { CastShadow(diameter: diameter, strength: 1 - lit * 0.85) }
            if lit > 0.001 || flare > 0 {
                if lit < 0.999 { halo(lit).mask { sided(lit) } } else { halo(lit) }
            }
        }
        .frame(width: diameter, height: diameter)
        .allowsHitTesting(false)
    }

    private func halo(_ lit: Double) -> some View {
        let light = palette.temperature(warmth)
        // Light spills late: a half-filled sphere is still mostly dark.
        let spill = pow(lit, 1.5)
        // In a pale room light can only show by being paler still.
        let far = palette.isDark ? light.glow : light.glow.mixed(with: light.core, by: 0.5)
        let near = palette.isDark ? light.face : light.core
        return ZStack {
            Halo(color: far, diameter: diameter, reach: 0.8 + flare * 0.15,
                 strength: spill * (palette.isDark ? 0.34 : 1.1) + flare * 0.35)
            Halo(color: near, diameter: diameter, reach: 0.24 + flare * 0.2,
                 strength: spill * (palette.isDark ? 0.42 : 0.8) + flare * 0.5)
        }
    }

    /// Until the sphere is full, only the side that is lit throws light.
    private func sided(_ lit: Double) -> some View {
        let side = LightSide(filling: filling, focus: focus)
        let away = lit + (1 - lit) * side.centred
        return LinearGradient(colors: [.black.opacity(away), .black.opacity(0.25 + 0.75 * away), .black],
                              startPoint: UnitPoint(x: 0.2, y: 0.5), endPoint: UnitPoint(x: 0.75, y: 0.5))
            // Wide enough that a corner never swings into view as it turns.
            .frame(width: diameter * Self.spread * 1.42, height: diameter * Self.spread * 1.42)
            .rotationEffect(.radians(side.angle))
    }
}

/// The sphere itself.
struct DiscFace: View {
    var diameter: CGFloat
    var warmth: Double
    var level: Double
    var filling: LightDisc.Filling
    var focus = UnitPoint.center
    var flare: Double = 0

    @Environment(\.palette) private var palette

    /// The room it needs, in diameters: the rim's own glow falls a little outside.
    static let spread: CGFloat = 1.3

    private var temperature: Temperature { palette.temperature(warmth) }
    private var lit: Double { min(max(level, 0), 1) }

    var body: some View {
        ZStack {
            UnlitSphere(diameter: diameter, level: lit, filling: filling)
                // Gone once it is covered, or its dark edge would draw a line round the light.
                .opacity(1 - max(lit - 0.9, 0) * 10)
            if lit > 0.001 {
                scatter
                LitSphere(diameter: diameter, temperature: temperature, focus: filling == .flood ? focus : .center,
                          reach: filling == .flood ? lit : 1, flare: flare)
                    .mask { front }
                if lit < 0.999 { closingRim }
            }
        }
        .frame(width: diameter, height: diameter)
        .compositingGroup()
        .allowsHitTesting(false)
    }

    // MARK: How far the light has got

    @ViewBuilder
    private var front: some View {
        switch filling {
        case .phase:
            // Full is full: softening the terminator must not leave a sliver of shade behind.
            // Porcelain takes a crisper edge than black, where the shade does the work.
            PhaseShape(progress: lit)
                .blur(radius: diameter * (palette.isDark ? 0.045 : 0.026) * min(1, (1 - lit) * 6))
                .frame(width: diameter, height: diameter)
        case .flood:
            RadialGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.16 + 0.5 * lit),
                                   .init(color: .black.opacity(0.8), location: 0.36 + 0.4 * lit),
                                   .init(color: .black.opacity(0.42), location: 0.56 + 0.3 * lit),
                                   .init(color: .black.opacity(0.13), location: 0.78 + 0.16 * lit), .init(color: .clear, location: 1)],
                           center: focus, startRadius: 0, endRadius: max(farthest * 1.45 * lit, 0.01))
                .frame(width: diameter, height: diameter)
        }
    }

    /// The distance from the focus to the opposite edge.
    private var farthest: CGFloat { diameter * (0.5 + hypot(focus.x - 0.5, focus.y - 0.5)) }

    /// Light travels through the glass ahead of the bright front, deeper in colour as it goes.
    private var scatter: some View {
        let reach = filling == .flood ? farthest * (0.35 + 1.5 * lit) : diameter * (0.4 + lit)
        let center = filling == .flood ? focus : UnitPoint(x: 1.02 - lit * 0.3, y: 0.5)
        let strength = min(lit * 5, 1) * (palette.isDark ? 0.62 : filling == .flood ? 0.8 : 0.16)
        let color = palette.isDark ? temperature.glow : temperature.face
        return RadialGradient(stops: [.init(color: color.opacity(strength).color, location: 0),
                                      .init(color: color.opacity(strength * 0.45).color, location: 0.45),
                                      .init(color: color.opacity(strength * 0.1).color, location: 0.78),
                                      .init(color: color.opacity(0).color, location: 1)],
                              center: center, startRadius: 0, endRadius: reach)
            .frame(width: diameter, height: diameter)
            .clipShape(.circle)
    }

    /// The bright edge that runs round from the side the light came from and meets itself.
    private var closingRim: some View {
        let side = LightSide(filling: filling, focus: focus)
        let width = max(diameter * 0.006, 0.6)
        // Gives way as the face behind it catches up in brightness. A light in the middle
        // reaches the whole edge at once, so it is spread thinner.
        let strength = min(lit * 8, 1) * (1 - pow(lit, 3) * 0.92) * (1 - side.centred * (1 - lit))
        let sided = filling == .flood ? lit * 0.5 : 0.25 + lit * 0.12
        let reach = sided + (0.5 - sided) * side.centred
        // Tapers to nothing at both ends, like light sliding round a lens.
        let taper = AngularGradient(stops: [
            .init(color: .black.opacity(side.centred), location: 0.5 - reach), .init(color: .black, location: 0.5 - reach * 0.55),
            .init(color: .black, location: 0.5 + reach * 0.55), .init(color: .black.opacity(side.centred), location: min(0.5 + reach, 1))
        ], center: .center)
        return ZStack {
            Circle().inset(by: width / 2)
                .stroke(temperature.glow.opacity(strength).color, lineWidth: diameter * 0.03)
                .blur(radius: diameter * 0.022)
                // Screen, not addition: adding clips red first and turns warm light yellow-green.
                .blendMode(palette.isDark ? .screen : .normal)
            Circle().inset(by: width / 2)
                .stroke(temperature.core.opacity(strength).color, lineWidth: width)
        }
        .mask { taper.frame(width: diameter * 1.4, height: diameter * 1.4) }
        // The gradient begins at three o'clock; turn its middle to face the light.
        .rotationEffect(.radians(side.angle + .pi))
    }
}
