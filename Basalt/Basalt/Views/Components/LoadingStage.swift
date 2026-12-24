import SwiftUI

/// Shows a screen's outline while it loads, then the screen itself in the same place.
///
/// Most loads finish before anyone could see an outline, and one that came and went would only be a
/// flicker. So nothing shows at first, and what does show fades in. When nothing was shown, the screen
/// appears at once instead of fading in too.
struct LoadingStage<Marks: View, Content: View>: View {
    var isLoading: Bool
    @ViewBuilder var outline: Marks
    @ViewBuilder var content: Content

    @Environment(\.self) private var environment
    @State private var isShown = false

    /// How long a load may take before the outline starts to appear.
    static var patience: Duration { .milliseconds(300) }

    var body: some View {
        ZStack(alignment: .top) {
            if isLoading {
                Outlined { outline }
                    .opacity(isShown ? 1 : 0)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Loading")
                    .accessibilityHidden(!isShown)
                    .transition(.opacity)
                    .task {
                        try? await Task.sleep(for: Self.patience)
                        guard !Task.isCancelled else { return }
                        withAnimation(environment.motion(Motion.settle)) { isShown = true }
                    }
                    .onDisappear { isShown = false }
            } else {
                content.transition(isShown ? .opacity : .identity)
            }
        }
        .animation(isShown ? environment.motion(Motion.settle) : nil, value: isLoading)
    }
}

/// The marks of a screen pressed in the sand, with one band of moonlight passing slowly over them.
///
/// They are laid out twice: once as hollows, and once bright but seen only where the light is.
private struct Outlined<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.palette) private var palette

    var body: some View {
        content
            .overlay {
                (palette.isDark ? palette.moon : palette.rim).color
                    .mask { content.environment(\.isCatchingLight, true) }
                    .mask { PassingLight() }
            }
            .environment(\.isOutlined, true)
            .allowsHitTesting(false)
    }
}

/// A wide soft band, square to the light on the sand, that crosses from the upper left, rests, and comes again.
struct PassingLight: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Seconds from one pass to the next, and how many of them it is on its way.
    static let period = 5.0
    static let crossing = 4.0
    /// Where the light stays when motion is reduced.
    static let still = 0.42

    /// Bright in the middle and rounded off both ways, so the band has no edge to see.
    private static let falloff = (0...16).map { step in
        let share = Double(step) / 16
        return Gradient.Stop(color: .black.opacity(pow(sin(share * .pi), 3)), location: share)
    }

    /// Where the middle of the light is, in widths of the screen. Taken from the clock, so a sheet and the
    /// screen behind it are crossed by the same light at the same time.
    static func place(at time: TimeInterval) -> Double {
        -0.8 + 2.6 * min(time.truncatingRemainder(dividingBy: period) / crossing, 1)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            let place = reduceMotion ? Self.still : Self.place(at: timeline.date.timeIntervalSinceReferenceDate)
            GeometryReader { proxy in
                LinearGradient(stops: Self.falloff, startPoint: .leading, endPoint: .trailing)
                    // Tall enough that its ends stay out of sight when it leans.
                    .frame(width: proxy.size.width, height: proxy.size.height + proxy.size.width * 1.4)
                    .rotationEffect(.degrees(26))
                    .position(x: proxy.size.width * place, y: proxy.size.height / 2)
            }
        }
        .accessibilityHidden(true)
    }
}
