import SwiftUI

/// The Mass on screen: it breathes, turns slowly, leans towards a touch, and the light in the room follows the
/// finger across it.
struct MassView: View {
    let state: MassState
    var diameter: CGFloat = 240
    /// Off where it is a small mark beside text, or inside something that scrolls.
    var isLive = true
    @State private var finger: CGPoint?
    @State private var isOnScreen = false
    @Environment(\.palette) private var palette
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.motion) private var motion

    /// The canvas is larger than the metal, to hold the glow and the shadow.
    private var side: CGFloat { diameter * 1.6 }

    var body: some View {
        Group {
            if isLive, !motion.isReduced {
                TimelineView(.animation(minimumInterval: 1 / 40, paused: !isOnScreen || scenePhase != .active)) { timeline in
                    face(at: timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600))
                }
            } else {
                face(at: 4)
            }
        }
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
        .animation(state == .resting ? motion.cool : motion.warm, value: state)
        .animation(motion.move, value: finger)
        .frame(width: side, height: side)
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .gesture(touch, including: isLive ? .all : .none)
        .accessibilityHidden(true)
    }

    private func face(at time: Double) -> some View {
        MassFace(pose: state.pose, light: light, diameter: diameter, studio: palette.studio, time: time)
    }

    /// Where the softbox hangs. A touch brings it to the finger.
    private var light: CGPoint {
        guard let finger else { return CGPoint(x: palette.studio.lightX, y: palette.studio.lightY) }
        let reach = diameter / 2
        return CGPoint(x: min(max((finger.x - reach) / reach, -1.3), 1.3), y: min(max((finger.y - reach) / reach, -1.3), 1.3))
    }

    private var touch: some Gesture {
        DragGesture(minimumDistance: 0).onChanged { finger = $0.location }.onEnded { _ in finger = nil }
    }
}

/// A small one at any temperature from cold to hot, for the end of a slide.
struct HeatedMass: View {
    let heat: Double
    let diameter: CGFloat
    @Environment(\.palette) private var palette

    var body: some View {
        MassFace(pose: .between(MassState.cold.pose, MassState.hot.pose, share: heat),
                 light: CGPoint(x: palette.studio.lightX, y: palette.studio.lightY), diameter: diameter, studio: palette.studio, time: 4)
            .frame(width: diameter * 1.6, height: diameter * 1.6)
            .frame(width: diameter, height: diameter)
            .accessibilityHidden(true)
    }
}

/// One frame of it. The pose and the light animate together, so the metal never shows two different moments.
private struct MassFace: View, Animatable {
    var pose: MassPose
    var light: CGPoint
    let diameter: CGFloat
    let studio: Studio
    let time: Double

    nonisolated var animatableData: AnimatablePair<MassPose.AnimatableData, CGPoint.AnimatableData> {
        get { AnimatablePair(pose.animatableData, light.animatableData) }
        set {
            pose.animatableData = newValue.first
            light.animatableData = newValue.second
        }
    }

    var body: some View {
        Canvas { context, size in
            var pose = pose, studio = studio
            studio.lightX = light.x
            studio.lightY = light.y
            studio.power = pose.power
            // It leans a little towards the light, and breathes. Heat makes the breath quicker and the core uneven.
            pose.leanX += (light.x + 0.5) * 0.09 + sin(time * 0.52) * 0.022
            pose.leanY += (light.y + 0.8) * 0.09 + cos(time * 0.41) * 0.022
            if pose.heat > 0.02 { pose.heat = min(pose.heat * (1 + 0.035 * sin(time * (0.9 + pose.heat))), 1) }
            MassDrawing(pose: pose, studio: studio, turn: time * 0.1, diameter: diameter)
                .draw(in: &context, center: CGPoint(x: size.width / 2, y: size.height / 2))
        }
    }
}

#if DEBUG
/// Every state, large and small, for `-screen mass`.
struct MassGallery: View {
    @State private var state = MassState.cold

    var body: some View {
        VStack(spacing: 44) {
            MassView(state: state)
            HStack(spacing: 28) {
                ForEach(MassState.allCases, id: \.self) { choice in
                    Button { state = choice } label: { MassView(state: choice, diameter: 28, isLive: false) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(choice.spoken)
                }
            }
            Text(state.spoken).type(.strong)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Ground() }
    }
}

/// The app icon, drawn by the same code as everything else. The picture in the asset catalog is this at 1024 pt.
struct IconArt: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            // The room is turned down, so that what lights the steel is its own core.
            var studio = Studio()
            studio.power = 0.45
            MassDrawing(pose: MassPose(heat: 1, soak: 0.6, skin: 0, leanX: 0, leanY: -0.1, crack: 0, power: 1), studio: studio,
                        turn: -.pi / 2, diameter: size.width * 0.8)
                .draw(in: &context, center: CGPoint(x: size.width / 2, y: size.height / 2))
        }
    }
}

#Preview("The Mass") { MassGallery() }
#Preview("App icon") { IconArt().frame(width: 340, height: 340) }
#endif
