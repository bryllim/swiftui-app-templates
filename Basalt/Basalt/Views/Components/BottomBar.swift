import SwiftUI

/// The low row. Two marks lie either side of the stone, which is home. At home the stone is already on
/// screen, so what starts a session takes its place.
struct BottomBar: View {
    var router: Router
    var pebble: Pebble
    /// `nil` when there is nothing to start.
    var onStart: (() -> Void)?

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment

    var body: some View {
        HStack(spacing: 0) {
            mark(.garden, .garden)
            Spacer(minLength: 0)
            middle
            Spacer(minLength: 0)
            mark(.ridges, .patterns)
        }
        .frame(height: Metrics.barHeight)
        .padding(.horizontal, Metrics.margin - 10)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    @ViewBuilder
    private var middle: some View {
        if router.place == .home {
            if let onStart {
                Button("Start", action: onStart).buttonStyle(PrimaryButtonStyle())
                    .transition(.blurFade)
            }
        } else {
            Button { go(.home) } label: {
                StoneView(pebble: pebble, mood: .awake, radius: 19, hasShadow: true)
                    .frame(width: 76, height: Metrics.barHeight)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(Place.home.title)
            .transition(.scale(scale: 1.6).combined(with: .opacity))
        }
    }

    private func mark(_ icon: Icon, _ place: Place) -> some View {
        let isHere = router.place == place
        return Button { go(isHere ? .home : place) } label: {
            IconView(icon, size: 26)
                .foregroundStyle(isHere ? palette.text.color : palette.mark.color)
                .layOnSand(palette)
                .frame(width: 56, height: Metrics.barHeight)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(place.title)
        .accessibilityAddTraits(isHere ? .isSelected : [])
    }

    private func go(_ place: Place) {
        haptics?.press()
        withAnimation(environment.motion(Motion.settle)) { router.place = place }
    }
}
