import SwiftUI

/// The end of a session: push the weight along its channel. It heats as it goes, and there is no way to do it by
/// accident with a phone lying on the floor.
struct SlideToFinish: View {
    var title = "Slide to finish"
    var spoken = "Finish session"
    /// Returns when it is done, one way or the other. If the screen is still here then, the weight goes back.
    let action: () async -> Void
    @State private var share = 0.0
    @State private var isBusy = false
    @Environment(\.motion) private var motion

    static let height: CGFloat = 64

    var body: some View {
        GeometryReader { proxy in
            let run = max(proxy.size.width - Self.height, 1)
            SlideFace(share: share, title: title, run: run)
                .contentShape(Capsule())
                .onSidewaysDrag({ drag in
                    guard !isBusy else { return }
                    share = min(max(drag.distance / run, 0), 1)
                }, ended: { drag in
                    guard !isBusy else { return }
                    // A flick has to be most of the way already, or the slide protects nothing.
                    if share > 0.9 || (share > 0.6 && drag.predictedDistance > run) { finish() } else { release() }
                })
                .onTapGesture(perform: nudge)
        }
        .frame(height: Self.height)
        // One click for every tenth of the way, like a ratchet.
        .sensoryFeedback(.selection, trigger: Int(share * 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { finish() }
    }

    private func finish() {
        guard !isBusy else { return }
        isBusy = true
        withAnimation(motion.settle) { share = 1 } completion: {
            Task {
                await action()
                isBusy = false
                release()
            }
        }
    }

    private func release() { withAnimation(motion.move) { share = 0 } }

    /// Someone who taps gets shown what to do instead.
    private func nudge() {
        guard !isBusy, !motion.isReduced else { return }
        withAnimation(motion.press) { share = 0.12 } completion: { release() }
    }
}

/// Everything follows from how far the weight has gone.
private struct SlideFace: View, Animatable {
    var share: Double
    let title: String
    let run: CGFloat
    @Environment(\.palette) private var palette

    nonisolated var animatableData: Double {
        get { share }
        set { share = newValue }
    }

    var body: some View {
        let height = SlideToFinish.height, travel = run * share
        ZStack(alignment: .leading) {
            Capsule().fill(Color(.sRGB, red: 0.045, green: 0.048, blue: 0.054)
                .shadow(.inner(color: .black.opacity(0.9), radius: 5, y: 3)))
            Capsule().strokeBorder(LinearGradient(colors: [.black.opacity(palette.isBright ? 0.35 : 0.6), .white.opacity(palette.isBright ? 0.9 : 0.22)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1)
            Text(title).type(.button).lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(.white.opacity(0.86))
                .padding(.leading, height + 4).padding(.trailing, 24)
                .frame(maxWidth: .infinity)
                // The weight pushes the words out of the way rather than running over them.
                .mask(alignment: .trailing) { Rectangle().padding(.leading, travel + height * 0.8).blur(radius: 6) }
                .opacity(max(1 - share * 1.5, 0))
            trail(to: travel + height / 2)
            HeatedMass(heat: share, diameter: height - 10).padding(5).offset(x: travel)
        }
    }

    /// The channel stays hot where the weight has been.
    private func trail(to end: CGFloat) -> some View {
        let tip = 0.3 + 0.62 * share
        return ZStack {
            ForEach([(18.0, 9.0, -0.12, 0.5), (7, 1.5, 0, 1), (2.5, 0.6, 0.16, 0.9)], id: \.0) { width, blur, lift, strength in
                Capsule()
                    .fill(LinearGradient(colors: [Heat.color(0.12).opacity(0.2), Heat.color(tip * 0.7 + lift), Heat.color(tip + lift)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(height: width).blur(radius: blur).opacity(strength)
            }
        }
        .padding(.leading, 30)
        .frame(width: max(end, 31), height: SlideToFinish.height)
        .opacity(min(share * 8, 1))
        .clipShape(Capsule())
    }
}

#Preview("Slide to finish") {
    SlideToFinish { try? await Task.sleep(for: .seconds(1)) }.padding(20)
        .frame(maxHeight: .infinity).background { Ground() }
}
