import SwiftUI

/// The app's character is the light itself, and this is how it is doing. It speaks wherever
/// the app has something to say about itself rather than about one habit.
enum LumenState: String, CaseIterable, Identifiable, Sendable {
    /// Nothing here yet: dark, with one lit edge.
    case asleep
    /// Before the first habit: a thin crescent, about to come up.
    case rising
    /// Everything due is done: full, and breathing.
    case awake
    /// Something was here and has gone: the last of the light.
    case fading
    /// Something stands in the way.
    case eclipsed

    var id: String { rawValue }
}

/// The light as a character: it leans towards a finger.
struct LumenView: View {
    var state: LumenState
    var diameter: CGFloat

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @GestureState private var finger: CGPoint?

    var body: some View {
        ZStack {
            switch state {
            case .asleep: SettledDisc(diameter: diameter, warmth: 0.5, level: 0)
            case .rising: SettledDisc(diameter: diameter, warmth: 0.15, level: 0.14, filling: .phase)
            case .awake:
                BreathingHalo(diameter: diameter, warmth: 0.5, level: 1)
                SettledDisc(diameter: diameter, warmth: 0.5, level: 1)
            case .fading: SettledDisc(diameter: diameter, warmth: 1, level: 0.14, filling: .phase).scaleEffect(x: -1)
            case .eclipsed: Eclipse(diameter: diameter, warmth: 0.85, lean: lean)
            }
        }
        .offset(x: lean.x * diameter * 0.05, y: lean.y * diameter * 0.05)
        .animation(environment.motion(Motion.follow), value: finger)
        .contentShape(.circle)
        .gesture(DragGesture(minimumDistance: 0).updating($finger) { value, finger, _ in finger = value.location })
        .accessibilityHidden(true)
    }

    /// Where the finger is from the middle, each way -1 to 1.
    private var lean: UnitPoint {
        guard let finger else { return .zero }
        return UnitPoint(x: min(max(finger.x / diameter * 2 - 1, -1), 1), y: min(max(finger.y / diameter * 2 - 1, -1), 1))
    }
}

/// A second halo that swells and settles behind a lit disc. It is a view of its own so that
/// its endless animation never mixes with the disc's.
struct BreathingHalo: View {
    var diameter: CGFloat
    var warmth: Double
    var level: Double
    /// The size to draw it at when `diameter` is still changing.
    var drawnAt: CGFloat?

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBreathingIn = false

    var body: some View {
        let light = palette.temperature(warmth)
        let size = max((drawnAt ?? diameter).rounded(), 1)
        Still(key: "breath|\(Int(warmth * 100))", side: size * 2.9, shown: diameter * 2.9, scale: 1) {
            Halo(color: palette.isDark ? light.glow : light.core, diameter: size, reach: 0.9, strength: palette.isDark ? 0.3 : 0.5)
        }
        .frame(width: diameter, height: diameter)
            .scaleEffect(isBreathingIn ? 1.09 : 1)
            .opacity(isBreathingIn ? 1 : 0.25)
            .opacity(level * level)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(Motion.breath) { isBreathingIn = true }
            }
    }
}

/// A dark body in front of the light, with one bright bead where the light finds a way past.
private struct Eclipse: View {
    var diameter: CGFloat
    var warmth: Double
    var lean: UnitPoint

    @Environment(\.palette) private var palette

    var body: some View {
        let light = palette.temperature(warmth)
        ZStack {
            Halo(color: palette.isDark ? light.glow : light.core, diameter: diameter, reach: 0.7, strength: palette.isDark ? 0.55 : 0.9)
            SettledCorona(warmth: warmth, diameter: diameter, strength: 1)
            Circle().stroke(light.core.color, lineWidth: max(diameter * 0.012, 0.8)).blur(radius: diameter * 0.004)
            bead(light)
            Circle().fill(RadialGradient(colors: [Pigment(0x17171A).color, Pigment(0x030304).color],
                                         center: UnitPoint(x: 0.45, y: 0.1), startRadius: 0, endRadius: diameter * 0.8))
                .padding(diameter * 0.004)
        }
        .frame(width: diameter, height: diameter)
    }

    private func bead(_ light: Temperature) -> some View {
        ZStack {
            Circle().fill(RadialGradient(stops: [.init(color: light.core.color, location: 0.1),
                                                 .init(color: light.face.opacity(0.42).color, location: 0.32),
                                                 .init(color: light.glow.opacity(0.12).color, location: 0.62),
                                                 .init(color: light.glow.opacity(0).color, location: 1)],
                                         center: .center, startRadius: 0, endRadius: diameter * 0.13))
                .frame(width: diameter * 0.26, height: diameter * 0.26)
            Circle().fill(light.core.color).frame(width: diameter * 0.045, height: diameter * 0.045).blur(radius: diameter * 0.005)
        }
        .offset(y: -diameter * 0.5)
        // Follows the finger round the edge.
        .rotationEffect(.degrees(38 + lean.x * 40))
        .blendMode(palette.isDark ? .screen : .normal)
    }
}

#Preview("States") {
    ScrollView {
        VStack(spacing: 110) {
            ForEach(LumenState.allCases) { LumenView(state: $0, diameter: 200) }
        }
        .padding(80)
    }
    .background(Palette.dark.ground.color)
}
