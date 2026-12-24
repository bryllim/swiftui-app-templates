import SwiftUI

/// The sphere with no light of its own, lit faintly from above by the room.
struct UnlitSphere: View {
    var diameter: CGFloat
    /// The rim gives way as the sphere's own light takes over.
    var level: Double
    var filling: LightDisc.Filling

    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(
                stops: [.init(color: palette.bodyLight.color, location: 0),
                        .init(color: palette.bodyMid.color, location: palette.isDark ? 0.42 : 0.5),
                        .init(color: palette.bodyShade.color, location: 1)],
                center: UnitPoint(x: 0.42, y: palette.isDark ? 0.02 : 0.2), startRadius: 0, endRadius: diameter * 0.92))
            if !palette.isDark {
                bounce
                if level > 0 { nightSide }
            }
            rim.opacity(1 - level * 0.7)
        }
        .clipShape(.circle)
    }

    /// Light coming back up off the floor, which is what makes porcelain look round.
    private var bounce: some View {
        Circle()
            .strokeBorder(LinearGradient(colors: [.clear, .clear, palette.pool.color], startPoint: .top, endPoint: .bottom),
                          lineWidth: diameter * 0.06)
            .blur(radius: diameter * 0.03)
            .opacity(0.8)
    }

    /// Next to a bright light the rest of a pale sphere looks dark. The shade is deepest
    /// along the terminator and lifts towards the far edge, where the room still reaches.
    @ViewBuilder
    private var nightSide: some View {
        let presence = min(level * 7, 1)
        switch filling {
        case .phase:
            let edge = 1 - level
            LinearGradient(stops: [.init(color: palette.nightSide.opacity(0.24 * presence).color, location: 0),
                                   .init(color: palette.nightSide.opacity(0.46 * presence).color, location: edge * 0.55),
                                   .init(color: palette.nightSide.opacity(0.78 * presence).color, location: edge)],
                           startPoint: .leading, endPoint: .trailing)
        case .flood:
            palette.nightSide.opacity(0.42 * presence).color
        }
    }

    private var rim: some View {
        let width = max(diameter * 0.0045, 0.7)
        let sweep = AngularGradient(stops: [
            .init(color: palette.rim.opacity(0.06).color, location: 0),
            .init(color: palette.rim.opacity(0.05).color, location: 0.42),
            .init(color: palette.rim.opacity(0.3).color, location: 0.58),
            .init(color: palette.rim.opacity(0.95).color, location: 0.74),
            .init(color: palette.rim.opacity(0.3).color, location: 0.88),
            .init(color: palette.rim.opacity(0.06).color, location: 1)
        ], center: .center)
        return ZStack {
            Circle().strokeBorder(sweep, lineWidth: diameter * 0.03).blur(radius: diameter * 0.022).opacity(0.38)
            Circle().strokeBorder(sweep, lineWidth: width)
        }
    }
}

/// Opal glass with a light inside it.
struct LitSphere: View {
    var diameter: CGFloat
    var temperature: Temperature
    var focus: UnitPoint
    /// How much of the sphere the light has crossed. Its colours travel with it, so the
    /// edge of the light is always the deepest part and never a grey fade.
    var reach: Double
    var flare: Double

    var body: some View {
        // The source sits behind the glass, so it only leans towards the finger.
        let lean = 1 - 0.55 * reach
        let source = UnitPoint(x: 0.5 + (focus.x - 0.5) * lean, y: 0.5 - 0.04 * reach + (focus.y - 0.5) * lean)
        let hot = 0.12 + flare * 0.22
        let edge = temperature.limb.mixed(with: temperature.face, by: 0.35 * reach + flare * 0.5)
        ZStack {
            Circle().fill(RadialGradient(
                stops: [.init(color: temperature.core.color, location: 0),
                        .init(color: temperature.core.color, location: hot),
                        // Eased in small steps. Straight from one colour to the next shows its corner as a ring.
                        .init(color: temperature.core.mixed(with: temperature.face, by: 0.16).color, location: hot + 0.13),
                        .init(color: temperature.core.mixed(with: temperature.face, by: 0.5).color, location: hot + 0.28),
                        .init(color: temperature.core.mixed(with: temperature.face, by: 0.84).color, location: hot + 0.43),
                        .init(color: temperature.face.mixed(with: edge, by: 0.12).color, location: hot + 0.57),
                        .init(color: edge.color, location: 1)],
                center: source, startRadius: 0, endRadius: diameter * (0.2 + 0.4 * reach)))
            // Thicker glass at the edge gathers the light again.
            Circle()
                .strokeBorder(LinearGradient(colors: [temperature.core.color, temperature.core.opacity(0).color],
                                             startPoint: .top, endPoint: .bottom), lineWidth: diameter * 0.04)
                .blur(radius: diameter * 0.024)
                .opacity(0.8)
        }
        .clipShape(.circle)
    }
}

/// On a pale ground the unlit sphere needs something to float over.
struct CastShadow: View {
    var diameter: CGFloat
    var strength: Double

    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            Circle().fill(palette.shadow.opacity(0.34 * strength).color)
                .scaleEffect(0.86).blur(radius: diameter * 0.1).offset(y: diameter * 0.17)
            Circle().fill(palette.shadow.opacity(0.22 * strength).color)
                .scaleEffect(0.95).blur(radius: diameter * 0.025).offset(y: diameter * 0.03)
        }
    }
}
