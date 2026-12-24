import SwiftUI

/// The pearl with a pulse: its light drifts as if the room were breathing, moves round when the mood
/// changes, and comes to a finger that touches it. With Reduce Motion on it holds still.
struct LivingPearl: View {
    let mood: PearlMood
    /// Set where the pearl is information. Otherwise VoiceOver skips it.
    var isDescribed = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breath = 0.0
    /// Where the finger is, from -1 to 1 across the pearl.
    @State private var finger: CGSize = .zero
    @State private var isTouched = false
    @State private var touches = 0

    var body: some View {
        GeometryReader { proxy in
            Breathing(light: mood.light, breath: breath, finger: finger, pull: isTouched ? 1 : 0)
                .animation(Motion.light.animation(reduced: reduceMotion), value: mood)
                .contentShape(Circle())
                .gesture(SpatialTapGesture().onEnded { touch($0.location, in: proxy.size, letsGo: true) })
                .onSidewaysDrag { touch($0.location, in: proxy.size) } ended: { _ in release() }
        }
        .aspectRatio(1, contentMode: .fit)
        .sensoryFeedback(Haptic.key, trigger: touches)
        .task(id: reduceMotion) {
            guard !reduceMotion else { return breath = 0 }
            withAnimation(.easeInOut(duration: 4.2).repeatForever()) { breath = 1 }
        }
        .task(id: touches) {
            guard touches > 0 else { return }
            try? await Task.sleep(for: .seconds(1.1))
            if !Task.isCancelled { release() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mood.spokenDescription)
        .accessibilityAddTraits(.isImage)
        .accessibilityHidden(!isDescribed)
    }

    private func touch(_ point: CGPoint, in size: CGSize, letsGo: Bool = false) {
        let place = CGSize(
            width: min(max(point.x / size.width * 2 - 1, -1.2), 1.2),
            height: min(max(point.y / size.height * 2 - 1, -1.2), 1.2)
        )
        withAnimation(Motion.count.animation(reduced: reduceMotion)) {
            finger = place
            isTouched = true
        }
        if letsGo { touches += 1 }
    }

    private func release() {
        withAnimation(Motion.light.animation(reduced: reduceMotion)) { isTouched = false }
    }
}

/// Mixes the mood's light with the drift and the finger, all of which animate on their own clocks.
private struct Breathing: View, Animatable {
    var light: PearlLight
    var breath: Double
    var finger: CGSize
    var pull: Double

    nonisolated var animatableData: AnimatablePair<PearlLight.Vector, AnimatablePair<Double, AnimatablePair<CGSize.AnimatableData, Double>>> {
        get { AnimatablePair(light.animatableData, AnimatablePair(breath, AnimatablePair(finger.animatableData, pull))) }
        set {
            light.animatableData = newValue.first
            breath = newValue.second.first
            finger.animatableData = newValue.second.second.first
            pull = newValue.second.second.second
        }
    }

    var body: some View {
        var shown = light
        shown.x += (breath - 0.5) * 0.16
        shown.z += (breath - 0.5) * 0.12
        shown.key *= 1 + (breath - 0.5) * 0.08
        return PearlSphere(light: shown.following(finger, strength: pull))
            .scaleEffect(1 + breath * 0.008)
    }
}

#Preview("Touch it") {
    LivingPearl(mood: .bright)
        .frame(width: 240)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .environment(\.colorScheme, .dark)
}
