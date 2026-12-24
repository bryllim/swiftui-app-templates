import Relief
import SwiftUI

/// The hours of the day as sand raked across the screen. Where more minutes were given the lines spread
/// apart and the field rises, and the stone rests on the crest of the hour being read.
struct PatternField: View {
    var hours: HourPattern
    /// The hour the stone is on.
    var hour: Int
    var height: CGFloat
    var onScrub: (Int?) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var displayScale
    @Environment(\.self) private var environment
    @Environment(\.isOutlined) private var isOutlined
    @State private var isTouching = false

    private static let lines = 17
    private static let stone: CGFloat = 19

    private var shown: [Int] { Array(hours.shown) }

    private func furrows(_ width: CGFloat) -> SandScene.Furrows {
        let most = max(shown.map(hours.eased).max() ?? 0, 0.001)
        let low: CGFloat = 46, high = height - 66
        return .init(base: height - 26, heights: shown.map { low + (high - low) * CGFloat(hours.eased($0) / most) },
                     left: Metrics.margin + 12, right: width - Metrics.margin - 12, lines: Self.lines)
    }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { proxy in
                let furrows = furrows(proxy.size.width)
                ZStack(alignment: .topLeading) {
                    if isOutlined {
                        OutlineOfField(furrows: furrows).stroke(MarkStyle(strength: 0.9), lineWidth: 2.5)
                    } else {
                        Developed(picture: .sand(.even(size: proxy.size, scale: max(displayScale, 2), isDark: palette.isDark, furrows: furrows)))
                            .fadingEdges(top: 16, bottom: 16)
                    }
                    Crest(place: Double(shown.firstIndex(of: hour) ?? 0), furrows: furrows) {
                        StoneView(mood: isTouching ? .working : .awake, radius: Self.stone, hasShadow: true)
                    }
                    .animation(environment.motion(isTouching ? Motion.follow : Motion.settle), value: hour)
                }
                .contentShape(.rect)
                .onSidewaysDrag { drag in
                    isTouching = true
                    onScrub(hour(at: drag.location.x, furrows))
                } ended: { _ in
                    isTouching = false
                    onScrub(nil)
                }
                .onTapGesture { onScrub(hour(at: $0.x, furrows)) }
            }
            .frame(height: height)
            marks
        }
    }

    private func hour(at x: CGFloat, _ furrows: SandScene.Furrows) -> Int {
        let share = min(max((x - furrows.left) / max(furrows.right - furrows.left, 1), 0), 1)
        return shown[Int((share * CGFloat(shown.count - 1)).rounded())]
    }

    /// Four hours are named, evenly spaced under the sand.
    private var marks: some View {
        GeometryReader { proxy in
            let furrows = furrows(proxy.size.width), step = max((shown.count - 1) / 3, 1)
            ForEach(Array(stride(from: 0, to: shown.count, by: step)), id: \.self) { index in
                Text(Wording.hour(shown[index])).textStyle(.caption).foregroundStyle(palette.textQuiet.color).lineLimit(1).fixedSize()
                    .layOnSand(palette)
                    .position(x: furrows.left + (furrows.right - furrows.left) * CGFloat(index) / CGFloat(shown.count - 1), y: proxy.size.height / 2)
            }
        }
        .frame(height: 24)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// Keeps what it holds on the top line while it moves across. The height has to be worked out again for every
/// frame, or the stone would cut straight through a hill between two hours.
private struct Crest<Content: View>: View, Animatable {
    /// How many hours along, with the part of the way to the next.
    var place: Double
    var furrows: SandScene.Furrows
    @ViewBuilder var content: Content

    nonisolated var animatableData: Double {
        get { place }
        set { place = newValue }
    }

    var body: some View {
        let x = furrows.left + (furrows.right - furrows.left) * place / Double(max(furrows.heights.count - 1, 1))
        content.position(x: x, y: furrows.base - furrows.height(at: x))
    }
}

/// The lines of the field before anything has been raked into them.
private struct OutlineOfField: Shape {
    var furrows: SandScene.Furrows

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for line in stride(from: 0, to: furrows.lines, by: 2) {
            let share = CGFloat(line) / CGFloat(max(furrows.lines - 1, 1))
            for x in stride(from: 0, through: rect.width, by: 6) {
                let point = CGPoint(x: x, y: furrows.base - furrows.height(at: x) * share)
                x == 0 ? path.move(to: point) : path.addLine(to: point)
            }
        }
        return path
    }
}
