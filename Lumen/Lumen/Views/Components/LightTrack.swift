import SwiftUI

/// A few stops on a line with a light to slide between them. Sets a time of day by its
/// temperature, and the hour the day ends.
///
/// It often sits in a page that scrolls, so it only follows a finger that sets off sideways.
struct LightTrack: View {
    var count: Int
    @Binding var index: Int
    var label: String
    /// What a stop is called, for VoiceOver.
    var name: (Int) -> String
    /// The warmth of the light at a place along the line, 0 to 1.
    var warmth: (Double) -> Double

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    /// Where the light is while a finger has it, 0 to 1.
    @State private var held: Double?

    static let thumb: CGFloat = 30
    static let height = Metrics.target + 4

    var body: some View {
        GeometryReader { proxy in
            let place = held ?? Double(index) / Double(max(count - 1, 1))
            let run = proxy.size.width - Self.thumb
            ZStack(alignment: .leading) {
                line(run: run)
                LightDisc(diameter: Self.thumb, warmth: warmth(place), level: 1)
                    .scaleEffect(held == nil ? 1 : 1.12)
                    .offset(x: run * place)
            }
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .onTapGesture { point in
                withAnimation(environment.motion(Motion.settle)) { choose(at: point.x, run: run) }
            }
            .onSidewaysDrag { drag in
                withAnimation(environment.motion(Motion.follow)) {
                    held = min(max((drag.location.x - Self.thumb / 2) / run, 0), 1)
                    choose(at: drag.location.x, run: run)
                }
            } ended: { _ in
                withAnimation(environment.motion(Motion.settle)) { held = nil }
            }
        }
        .frame(height: Self.height)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(name(index))
        .accessibilityAdjustableAction { direction in
            index = min(max(index + (direction == .increment ? 1 : -1), 0), count - 1)
        }
    }

    private func line(run: CGFloat) -> some View {
        let stops = (0...6).map { step in
            let light = palette.temperature(warmth(Double(step) / 6))
            return (palette.isDark ? light.face : light.limb).opacity(palette.isDark ? 0.55 : 1).color
        }
        return ZStack(alignment: .leading) {
            Capsule().fill(LinearGradient(colors: stops, startPoint: .leading, endPoint: .trailing))
                .frame(width: run, height: 1.5)
            ForEach(0..<count, id: \.self) { stop in
                Circle().fill(palette.isDark ? palette.text.color : palette.textQuiet.color)
                    .frame(width: 5, height: 5)
                    .offset(x: run * CGFloat(stop) / CGFloat(max(count - 1, 1)) - 2.5)
            }
        }
        .offset(x: Self.thumb / 2)
    }

    private func choose(at x: CGFloat, run: CGFloat) {
        let place = (x - Self.thumb / 2) / max(run, 1)
        let nearest = min(max(Int((place * CGFloat(count - 1)).rounded()), 0), count - 1)
        guard nearest != index else { return }
        haptics?.tick()
        index = nearest
    }
}

#if DEBUG
#Preview("Track") {
    @Previewable @State var part = 1
    PreviewStage(.loaded) { _ in
        LightTrack(count: 4, index: $part, label: "Time of day", name: { DayPart.allCases[$0].name }, warmth: { $0 })
            .padding(40)
    }
}
#endif
