import SwiftUI

/// Shows a screen's skeleton while it loads, then the screen itself in the same place.
///
/// Most loads finish before anyone could see a skeleton, and one that came and went would only flicker.
/// So it waits a moment before it starts to appear.
struct LoadingStage<Bones: View, Content: View>: View {
    var isLoading: Bool
    @ViewBuilder var skeleton: Bones
    @ViewBuilder var content: Content

    @Environment(\.self) private var environment
    @State private var isShown = false

    static var patience: Duration { .milliseconds(300) }

    var body: some View {
        ZStack(alignment: .top) {
            if isLoading {
                LampLit { skeleton }
                    .opacity(isShown ? 1 : 0)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Loading")
                    .accessibilityHidden(!isShown)
                    .transition(.opacity)
                    .task {
                        try? await Task.sleep(for: Self.patience)
                        guard !Task.isCancelled else { return }
                        withAnimation(environment.motion(Motion.fade)) { isShown = true }
                    }
                    .onDisappear { isShown = false }
            } else {
                content.transition(isShown ? .opacity : .identity)
            }
        }
        .animation(isShown ? environment.motion(Motion.fade) : nil, value: isLoading)
    }
}

/// Marks in the dark, with the instrument's lamp passing slowly across them.
private struct LampLit<Content: View>: View {
    @ViewBuilder var content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static var falloff: [Gradient.Stop] {
        (0...12).map { step in
            let share = Double(step) / 12
            return Gradient.Stop(color: .black.opacity(0.24 + 0.76 * pow(sin(share * .pi), 3)), location: share)
        }
    }

    /// Where the lamp is, in widths of the screen. From the clock, so everything is crossed by one lamp.
    static func place(at time: TimeInterval) -> Double {
        -0.8 + 2.6 * min(time.truncatingRemainder(dividingBy: 3.6) / 2.8, 1)
    }

    var body: some View {
        content
            .mask {
                TimelineView(.animation(paused: reduceMotion)) { clock in
                    let place = reduceMotion ? 0.5 : Self.place(at: clock.date.timeIntervalSinceReferenceDate)
                    GeometryReader { proxy in
                        Color.black.opacity(0.24)
                        LinearGradient(stops: Self.falloff, startPoint: .leading, endPoint: .trailing)
                            .frame(width: proxy.size.width, height: proxy.size.height + proxy.size.width)
                            .rotationEffect(.degrees(14))
                            .position(x: proxy.size.width * place, y: proxy.size.height / 2)
                    }
                }
            }
            .allowsHitTesting(false)
    }
}

/// A quiet bar where words will be. It is laid out as text of the same kind and length, which is never
/// drawn, so it takes the room the words will take at every text size.
struct SkeletonBar: View {
    var like: String
    var style: TextStyle

    @Environment(\.palette) private var palette

    init(_ like: String, _ style: TextStyle) { (self.like, self.style) = (like, style) }

    var body: some View {
        Text(like).textStyle(style).lineLimit(1).hidden()
            .overlay {
                GeometryReader { proxy in
                    RoundedRectangle(cornerRadius: 2).fill(palette.text.opacity(0.3).color)
                        .frame(height: proxy.size.height * 0.42)
                        .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                }
            }
    }
}
