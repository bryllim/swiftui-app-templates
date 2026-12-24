import SwiftUI

/// The space behind every screen. It starts dark and takes on the light of whatever
/// has been done today, a step at a time.
struct Room: View {
    /// 0 with nothing done, 1 with everything.
    var brightness: Double
    /// The average warmth of the lights that are on.
    var warmth: Double
    /// Where the light comes from, down the height of the screen.
    var height: CGFloat = 0.4

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    var body: some View {
        let light = palette.light(brightness: brightness, warmth: warmth)
        GeometryReader { proxy in
            let reach = max(proxy.size.width, proxy.size.height) * 0.72
            ZStack {
                light.edge.color
                RadialGradient(stops: [.init(color: light.pool.color, location: 0),
                                       .init(color: light.pool.mixed(with: light.edge, by: 0.5).color, location: 0.4),
                                       .init(color: light.pool.mixed(with: light.edge, by: 0.86).color, location: 0.72),
                                       .init(color: light.edge.color, location: 1)],
                               center: UnitPoint(x: 0.5, y: height), startRadius: 0, endRadius: reach)
                Grain()
            }
        }
        .ignoresSafeArea()
        .animation(environment.motion(Motion.ambient), value: brightness)
        .animation(environment.motion(Motion.ambient), value: warmth)
        .accessibilityHidden(true)
    }
}

extension Palette {
    /// The room's two tones once some lights are on: around them, and at its far edges.
    func light(brightness: Double, warmth: Double) -> (pool: Pigment, edge: Pigment) {
        let temperature = self.temperature(warmth)
        let amount = min(max(brightness, 0), 1)
        if isDark {
            // The room lifts by a step of grey with only a breath of the light's colour in it.
            // Any more and black turns brown; the warmth belongs to the discs.
            let air = Pigment(0x8C8C92).mixed(with: temperature.glow, by: 0.3)
            return (pool.mixed(with: air, by: amount * 0.075), ground)
        }
        return (pool.mixed(with: temperature.core, by: amount * 0.75),
                ground.mixed(with: temperature.face, by: amount * 0.42))
    }
}

#Preview("Room") {
    HStack(spacing: 0) {
        ForEach([0, 0.35, 0.7, 1], id: \.self) { Room(brightness: $0, warmth: 0.6) }
    }
}
