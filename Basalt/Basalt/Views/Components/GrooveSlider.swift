import SwiftUI

/// A pebble in a groove. It rests on one of a few values.
struct GrooveSlider: View {
    var values: [Int]
    @Binding var value: Int
    /// Called once the finger has gone, or after a tap.
    var onSettled: (Int) -> Void = { _ in }
    var label: String
    var spoken: (Int) -> String

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics
    @Environment(\.isOutlined) private var isOutlined

    private static let radius: CGFloat = 13

    /// A stored value that is not among the choices sits at the nearest one until it is moved.
    private var index: Int { values.indices.min { abs(values[$0] - value) < abs(values[$1] - value) } ?? 0 }

    var body: some View {
        GeometryReader { proxy in
            let run = proxy.size.width - Self.radius * 2
            ZStack(alignment: .leading) {
                Capsule().fill(MarkStyle(strength: isOutlined ? 1 : 1.5)).frame(height: 6)
                StoneView(pebble: .round, mood: .awake, radius: Self.radius, hasShadow: true)
                    .offset(x: run * share)
                    .animation(environment.motion(Motion.follow), value: index)
            }
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .onSidewaysDrag { move(to: $0.location.x, run: run) } ended: { _ in onSettled(value) }
            .onTapGesture { point in
                move(to: point.x, run: run)
                onSettled(value)
            }
        }
        .frame(height: Metrics.target)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(spoken(value))
        .accessibilityAdjustableAction { direction in
            let next = min(max(index + (direction == .increment ? 1 : -1), 0), values.count - 1)
            value = values[next]
            onSettled(value)
        }
    }

    private var share: CGFloat { CGFloat(index) / CGFloat(max(values.count - 1, 1)) }

    private func move(to x: CGFloat, run: CGFloat) {
        let share = min(max((x - Self.radius) / max(run, 1), 0), 1)
        let next = values[Int((share * CGFloat(values.count - 1)).rounded())]
        guard next != value else { return }
        value = next
        haptics?.ring(isFifth: false)
    }
}

/// A number, what it is for, and the groove that sets it.
struct NumberRow: View {
    var title: String
    var values: [Int]
    @Binding var value: Int
    var onSettled: (Int) -> Void = { _ in }
    var words: (Int) -> String
    var spoken: (Int) -> String

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PairRow(title: title, value: words(value)).accessibilityHidden(true)
            GrooveSlider(values: values, value: $value, onSettled: onSettled, label: title, spoken: spoken)
        }
        .padding(.top, 14)
        .padding(.bottom, 4)
    }
}

/// A name on the left and what it is on the right, or one above the other where there is no room.
struct PairRow: View {
    var title: String
    var value: String

    @Environment(\.palette) private var palette

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.medium) {
                name.lineLimit(1)
                Spacer(minLength: 0)
                detail.lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) { name; detail }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var name: some View { Text(title).textStyle(.body).foregroundStyle(palette.text.color).layOnSand(palette) }
    private var detail: some View { Text(value).textStyle(.body).foregroundStyle(palette.textQuiet.color).layOnSand(palette) }
}

#if DEBUG
private struct GroovePreview: View {
    @State private var minutes = 25

    var body: some View {
        NumberRow(title: "Session", values: BasaltSettings.focusChoices, value: $minutes, words: Wording.duration, spoken: Wording.spokenDuration)
            .padding(Metrics.margin)
            .frame(maxHeight: .infinity)
            .background { EvenSand() }
    }
}

#Preview("Groove") { GroovePreview() }
#endif
