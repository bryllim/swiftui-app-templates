import SwiftUI

/// A switch: a steel bead in a dark slot that goes warm when it is on.
struct KlangToggle: View {
    let title: String
    var detail: String?
    let isOn: Bool
    let change: (Bool) -> Void
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    var body: some View {
        Button { change(!isOn) } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).type(.strong)
                    if let detail { Text(detail).type(.label).foregroundStyle(palette.inkSoft.color) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                ZStack(alignment: isOn ? .trailing : .leading) {
                    Capsule().fill(isOn ? Heat.color(0.62) : palette.ink.color.opacity(0.16))
                    Circle().fill(.white).padding(2.5).shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                }
                .frame(width: 50, height: 30)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(motion.settle, value: isOn)
        .sensoryFeedback(.impact(weight: .light), trigger: isOn)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityHint(detail ?? "")
        .accessibilityAddTraits(.isToggle)
        .accessibilityAction { change(!isOn) }
    }
}

/// Two or three choices as words, with one mark that slides under the chosen one.
struct ChoiceBar<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    let selection: Value
    let choose: (Value) -> Void
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion
    @Namespace private var space

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button {
                    withAnimation(motion.settle) { choose(option.value) }
                } label: {
                    Text(option.title)
                        .type(.labelStrong)
                        .lineLimit(1).minimumScaleFactor(0.55)
                        .foregroundStyle((isSelected ? palette.ink : palette.inkSoft).color)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.horizontal, 6)
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Rectangle().fill(palette.ink.color).frame(height: 1.5).matchedGeometryEffect(id: "choice", in: space)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .background(alignment: .bottom) { Hairline() }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// A setting read like a gauge: the choices as large figures, one lit. For a handful of short values.
struct FigureChoice<Value: Hashable>: View {
    let options: [(value: Value, title: String, spoken: String)]
    let selection: Value
    let choose: (Value) -> Void
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 26) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button { withAnimation(motion.swap) { choose(option.value) } } label: {
                    Text(option.title).type(.choice).lineLimit(1).minimumScaleFactor(0.5)
                        .foregroundStyle(palette.ink.color)
                        .opacity(isSelected ? 1 : palette.isBright ? 0.5 : 0.42)
                        .frame(minWidth: 44, minHeight: 52, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.spoken)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// A line to write on.
struct KlangField: View {
    let prompt: String
    @Binding var text: String
    var style: TypeStyle = .title
    var icon: Icon?
    @FocusState private var isFocused: Bool
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                if let icon { IconView(icon, size: 22).foregroundStyle(palette.inkSoft.color) }
                TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(palette.inkSoft.color), axis: .vertical)
                    .type(style)
                    .lineLimit(1...3)
                    .focused($isFocused)
                    .submitLabel(.done)
                    .onChange(of: text) { _, new in
                        // A vertical field takes Return as a new line; here it means finished.
                        guard new.contains("\n") else { return }
                        text = new.replacingOccurrences(of: "\n", with: "")
                        isFocused = false
                    }
                if !text.isEmpty, isFocused {
                    IconButton(icon: .close, label: "Clear \(prompt.lowercased())", size: 18) { text = "" }
                }
            }
            .frame(minHeight: 48)
            Rectangle().fill((isFocused ? palette.ink : palette.rule).color).frame(height: 1)
        }
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
        .animation(motion.press, value: isFocused)
    }
}

/// Label on the left, a number between two keys on the right.
struct StepperRow: View {
    let title: String
    let value: String
    var spokenValue: String?
    let change: (Int) -> Void
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Text(title).type(.strong)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            HStack(spacing: 0) {
                key(.minus, -1)
                Text(value).type(.figure).lineLimit(1).minimumScaleFactor(0.5).frame(minWidth: 96)
                    .contentTransition(.identity)
                key(.plus, 1)
            }
        }
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spokenValue ?? value)
        .accessibilityAdjustableAction { change($0 == .increment ? 1 : -1) }
    }

    private func key(_ icon: Icon, _ step: Int) -> some View {
        Button { change(step) } label: {
            IconView(icon, size: 20).frame(width: 52, height: 48).contentShape(Rectangle())
        }
        .buttonStyle(QuietStyle())
        .buttonRepeatBehavior(.enabled)
    }
}

#Preview("Controls") {
    @Previewable @State var on = true
    @Previewable @State var choice = 1
    @Previewable @State var name = "Heavy squats"
    VStack(spacing: 28) {
        KlangToggle(title: "Tell me when rest is over", detail: "Only when Klang is not on screen.", isOn: on) { on = $0 }
        ChoiceBar(options: [(0, "8 weeks"), (1, "6 months"), (2, "All")], selection: choice) { choice = $0 }
        KlangField(prompt: "Name", text: $name)
        StepperRow(title: "Reps", value: "\(choice)") { choice += $0 }
    }
    .padding(20)
}
