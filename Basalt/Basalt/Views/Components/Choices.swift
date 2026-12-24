import SwiftUI

/// A few words to choose between. The chosen one has a groove drawn under it.
struct WordChoice<Value: Hashable>: View {
    var label: String
    var options: [Value]
    var selected: Value
    var words: (Value) -> String
    var onChoose: (Value) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 24) { choices }
            VStack(alignment: .leading, spacing: 0) { choices }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private var choices: some View {
        ForEach(options, id: \.self) { option in
            let isSelected = option == selected
            Button {
                haptics?.press()
                withAnimation(environment.motion(Motion.tap)) { onChoose(option) }
            } label: {
                Text(words(option)).textStyle(.body)
                    .foregroundStyle(isSelected ? palette.text.color : palette.textQuiet.color)
                    .layOnSand(palette)
                    .chosen(isSelected)
                    .frame(minWidth: Metrics.target, minHeight: 48, alignment: .leading)
            }
            .buttonStyle(PressStyle())
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

extension View {
    /// Draws the line under a chosen word. A screen that is still loading has not chosen anything.
    func chosen(_ isChosen: Bool) -> some View { modifier(ChosenLine(isChosen: isChosen)) }
}

private struct ChosenLine: ViewModifier {
    var isChosen: Bool
    @Environment(\.palette) private var palette
    @Environment(\.isOutlined) private var isOutlined

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            Capsule().fill(palette.text.color).frame(height: 1.5).offset(y: 6).opacity(isChosen && !isOutlined ? 1 : 0)
        }
    }
}

/// On or off: a pebble at one end of a short groove or the other, wet when on. It says which in words too.
struct StoneSwitch: View {
    var title: String
    var isOn: Bool
    var onChange: (Bool) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics

    var body: some View {
        Button {
            haptics?.press()
            onChange(!isOn)
        } label: {
            HStack(spacing: 14) {
                Text(title).textStyle(.body).foregroundStyle(palette.text.color).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(isOn ? "On" : "Off").textStyle(.body).foregroundStyle(palette.textQuiet.color)
                Capsule().fill(MarkStyle(strength: 1.5)).frame(width: 52, height: 26)
                    .overlay(alignment: isOn ? .trailing : .leading) {
                        StoneView(pebble: .round, mood: isOn ? .working : .settled, radius: 12, hasShadow: true).padding(.horizontal, 1)
                    }
                    .animation(environment.motion(Motion.settle), value: isOn)
            }
            .layOnSand(palette)
            .frame(minHeight: 52)
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
        .accessibilityAction { onChange(!isOn) }
    }
}

/// Lays things side by side and starts another line when one is full.
struct WrapLayout: Layout {
    var spacing: CGFloat = 22
    var lineSpacing: CGFloat = 0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let spots = places(in: proposal.width ?? .infinity, subviews)
        return CGSize(width: proposal.width ?? spots.map(\.maxX).max() ?? 0, height: spots.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, spot) in zip(subviews, places(in: bounds.width, subviews)) {
            view.place(at: CGPoint(x: bounds.minX + spot.minX, y: bounds.minY + spot.minY), proposal: ProposedViewSize(spot.size))
        }
    }

    private func places(in width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        var spots: [CGRect] = [], corner = CGPoint.zero, line: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if corner.x > 0, corner.x + size.width > width {
                corner = CGPoint(x: 0, y: corner.y + line + lineSpacing)
                line = 0
            }
            spots.append(CGRect(origin: corner, size: size))
            corner.x += size.width + spacing
            line = max(line, size.height)
        }
        return spots
    }
}

/// Words typed straight onto the sheet, with a line under them.
struct LineField: View {
    var prompt: String
    @Binding var text: String
    var style = TextStyle.body
    var isMultiline = false
    /// Said by VoiceOver, and shown nowhere.
    var label: String

    @Environment(\.palette) private var palette
    @Environment(\.isOutlined) private var isOutlined

    var body: some View {
        VStack(spacing: 10) {
            Group {
                if isOutlined {
                    Text(text.isEmpty ? prompt : text).textStyle(style).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    TextField(label, text: $text, prompt: Text(prompt).foregroundStyle(palette.textQuiet.color), axis: isMultiline ? .vertical : .horizontal)
                        .textFieldStyle(.plain)
                        .textStyle(style)
                        .foregroundStyle(palette.text.color)
                        .tint(palette.text.color)
                        .lineLimit(isMultiline ? 1...5 : 1...1)
                        .accessibilityLabel(label)
                }
            }
            .frame(minHeight: Metrics.target)
            SandLine()
        }
    }
}
