import SwiftUI

/// Shows a screen's skeleton while it loads, then the screen itself in the same place.
///
/// Most loads finish before anyone could see a skeleton, and one that came and went would
/// only be a flicker. So nothing shows at first, and what does show fades in. When nothing
/// was shown, the screen appears at once instead of fading in too.
struct LoadingStage<Bones: View, Content: View>: View {
    var isLoading: Bool
    /// For something that loads along with what is beside it. The larger part speaks for both.
    var isPart = false
    @ViewBuilder var skeleton: Bones
    @ViewBuilder var content: Content

    @Environment(\.self) private var environment
    @State private var isShown = false

    /// How long a load may take before the skeleton starts to appear.
    static var patience: Duration { .milliseconds(300) }

    var body: some View {
        ZStack(alignment: .top) {
            if isLoading {
                Skeleton(hasPool: !isPart) { skeleton }
                    .opacity(isShown ? 1 : 0)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Loading")
                    .accessibilityHidden(!isShown || isPart)
                    .transition(.opacity)
                    .task {
                        try? await Task.sleep(for: Self.patience)
                        guard !Task.isCancelled else { return }
                        withAnimation(environment.motion(Motion.dusk)) { isShown = true }
                    }
                    .onDisappear { isShown = false }
            } else {
                content.transition(isShown ? .opacity : .identity)
            }
        }
        .animation(isShown ? environment.motion(Motion.fade) : nil, value: isLoading)
    }
}

/// The outline of a screen in an unlit room, with one light passing slowly across it.
///
/// The marks are laid out twice: once faint, and once bright but seen only where the
/// light is. Each mark knows how to be both, so discs catch it on their rims.
struct Skeleton<Content: View>: View {
    var hasPool = true
    @ViewBuilder var content: Content

    var body: some View {
        content
            .background { if hasPool { PassingLight(isPool: true) } }
            .overlay {
                DayColours().mask { content.environment(\.isCatchingLight, true).compositingGroup() }
                    .mask { PassingLight(isPool: false) }
            }
            .allowsHitTesting(false)
    }
}

/// The colours the light has as it goes: a morning's on the left, an evening's on the right.
private struct DayColours: View {
    @Environment(\.palette) private var palette

    var body: some View {
        LinearGradient(colors: (0...4).map { step in
            let light = palette.temperature(Double(step) / 4)
            // White would be lost in a pale room, so there it is gold, like every other light in it.
            return (palette.isDark ? light.face : light.face.mixed(with: light.limb, by: 0.6)).color
        }, startPoint: .leading, endPoint: .trailing)
    }
}

/// A wide, soft, slightly leaning beam that crosses from left to right, rests, and comes again.
struct PassingLight: View {
    /// The faint pool it throws on the room, or the beam that marks are seen by.
    var isPool: Bool

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Seconds from one pass to the next, and how many of them it is on its way.
    static let period = 5.0
    static let crossing = 4.2
    /// Where the light stays when motion is reduced.
    static let still = 0.44

    /// Bright in the middle and rounded off both ways, so the beam has no edge or ridge to see.
    private static let falloff = (0...16).map { step in
        let share = Double(step) / 16
        return Gradient.Stop(color: .black.opacity(pow(sin(share * .pi), 3)), location: share)
    }

    /// Where the middle of the light is, in widths of the screen. Taken from the clock, so a
    /// sheet and the screen behind it are crossed by the same light at the same time.
    static func place(at time: TimeInterval) -> Double {
        let share = min(time.truncatingRemainder(dividingBy: period) / crossing, 1)
        return -0.75 + 2.5 * share
    }

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let place = reduceMotion ? Self.still : Self.place(at: timeline.date.timeIntervalSinceReferenceDate)
            GeometryReader { proxy in
                if isPool { pool(proxy.size, at: place) } else { beam(proxy.size, at: place) }
            }
        }
        .accessibilityHidden(true)
    }

    private func beam(_ size: CGSize, at place: Double) -> some View {
        LinearGradient(stops: Self.falloff, startPoint: .leading, endPoint: .trailing)
            // Tall enough that its ends stay out of sight when it leans.
            .frame(width: size.width * 0.95, height: size.height + size.width)
            .rotationEffect(.degrees(12))
            .position(x: size.width * place, y: size.height / 2)
    }

    private func pool(_ size: CGSize, at place: Double) -> some View {
        let light = palette.rim
        let strength = palette.isDark ? 0.075 : 0.6
        return EllipticalGradient(stops: [.init(color: light.opacity(strength).color, location: 0),
                                          .init(color: light.opacity(strength * 0.4).color, location: 0.45),
                                          .init(color: light.opacity(0).color, location: 1)])
            .frame(width: size.width * 1.5, height: size.height)
            .position(x: size.width * place, y: size.height / 2)
    }
}

extension EnvironmentValues {
    /// True for the bright copy of a skeleton's marks, which is only seen where the light passes.
    var isCatchingLight: Bool {
        get { self[CatchingLightKey.self] }
        set { self[CatchingLightKey.self] = newValue }
    }
}

private struct CatchingLightKey: EnvironmentKey {
    static let defaultValue = false
}
