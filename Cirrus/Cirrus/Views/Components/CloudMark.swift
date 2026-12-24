import SkyEngine
import SwiftUI

/// The cloud by itself: Cirrus's character. No face and no outline; it speaks by what it is doing.
struct CloudMark: View {
    var mood: Portrait.Mood
    /// How wide the cloud is drawn.
    var width: CGFloat

    @State private var picture: CGImage?
    @State private var isPressed = false
    @State private var isDense = false
    @Environment(\.studio) private var studio
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Subject: Equatable {
        var mood: Portrait.Mood
        var isLight: Bool
    }

    var body: some View {
        ZStack {
            if let picture {
                Image(decorative: picture, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .id(ObjectIdentifier(picture))
                    .transition(.opacity)
            }
        }
        .frame(width: width, height: width / Portrait.shape)
        // Touching vapour parts it: it spreads and thins, then draws itself together again.
        .scaleEffect(isPressed ? 1.06 : 1)
        .blur(radius: isPressed ? width * 0.012 : 0)
        .opacity(isPressed ? 0.72 : mood == .gathering && !reduceMotion ? (isDense ? 1 : 0.72) : 1)
        .contentShape(.rect)
        .onLongPressGesture(minimumDuration: 60, maximumDistance: 40, perform: {}, onPressingChanged: { isDown in
            withAnimation(isDown ? .easeOut(duration: 0.25) : .easeInOut(duration: 0.9)) { isPressed = isDown }
        })
        .task(id: Subject(mood: mood, isLight: scheme == .light)) {
            guard let studio else { return }
            let made = await studio.portrait(mood, onLight: scheme == .light, small: width <= 64)
            withAnimation(.easeInOut(duration: 0.4)) { picture = made }
            guard width > 64 else { return }
            // Shown from a sketch first; drawn again once the real cloud has been made.
            for await _ in await studio.arrivals() { picture = await studio.portrait(mood, onLight: scheme == .light, small: false) }
        }
        .onAppear {
            guard mood == .gathering, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { isDense = true }
        }
        .accessibilityHidden(true)
    }
}

private struct StudioKey: EnvironmentKey {
    static let defaultValue: SkyStudio? = nil
}

extension EnvironmentValues {
    var studio: SkyStudio? {
        get { self[StudioKey.self] }
        set { self[StudioKey.self] = newValue }
    }
}
