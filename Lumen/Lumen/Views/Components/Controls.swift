import SwiftUI

/// The one main action on a surface, at full strength.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.self) private var environment

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.bodyStrong)
            .multilineTextAlignment(.center)
            .foregroundStyle(palette.onFill.color)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(palette.fill.color, in: .capsule)
            .opacity(isEnabled ? (configuration.isPressed ? 0.86 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(environment.motion(Motion.tap), value: configuration.isPressed)
    }
}

/// Everything else you can press: words alone.
struct TextButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.body)
            .multilineTextAlignment(.center)
            .foregroundStyle(palette.text.color)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.5 : 0.8)
    }
}

/// Dims slightly under the finger. For rows and icons that act as buttons.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

struct IconButton: View {
    var icon: Icon
    var label: String
    var action: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            IconView(icon, size: 22)
                .foregroundStyle(palette.text.color)
                .frame(minWidth: Metrics.target, minHeight: Metrics.target)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

/// One line to write on, over a hairline that brightens while it has the keyboard.
struct LineTextField: View {
    var prompt: String
    @Binding var text: String
    var style = TextStyle.title
    var axis = Axis.horizontal
    var isWrong = false
    var alignment = TextAlignment.leading
    /// Return ends editing instead of adding a line, however many lines the text wraps to.
    var isOneParagraph = false
    /// Lets the screen around it hand over the keyboard. Left out, the field sees to itself.
    var focus: FocusState<Bool>.Binding?

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @FocusState private var ownFocus: Bool

    private var focused: FocusState<Bool>.Binding { focus ?? $ownFocus }
    private var isFocused: Bool { focused.wrappedValue }

    var body: some View {
        VStack(spacing: 10) {
            TextField("", text: $text, axis: axis)
                .textFieldStyle(.plain)
                .textStyle(style)
                .multilineTextAlignment(alignment)
                .foregroundStyle(palette.text.color)
                .tint(palette.text.color)
                .focused(focused)
                .frame(minHeight: Metrics.target)
                .accessibilityLabel(prompt)
                // Drawn here because the field's own prompt does not follow the alignment.
                .background(alignment: alignment == .center ? .center : .leading) {
                    Text(prompt).textStyle(style).foregroundStyle(palette.textQuiet.color)
                        .opacity(text.isEmpty ? 1 : 0)
                        .accessibilityHidden(true)
                }
            Rectangle()
                .fill(isFocused || isWrong ? palette.text.color : palette.hairline.color)
                .frame(height: 1)
        }
        .contentShape(.rect)
        .onTapGesture { focused.wrappedValue = true }
        .onChange(of: text) { _, new in
            guard isOneParagraph, new.contains(where: \.isNewline) else { return }
            text = new.filter { !$0.isNewline }
            focused.wrappedValue = false
        }
        .animation(environment.motion(Motion.tap), value: isFocused)
    }
}

/// A switch whose thumb is a light: it comes on as it slides across.
struct LightToggle: View {
    var title: String
    var detail: String?
    @Binding var isOn: Bool

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment

    var body: some View {
        Button(action: flip) {
            HStack(spacing: Metrics.medium) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).textStyle(.body).foregroundStyle(palette.text.color)
                    if let detail {
                        Text(detail).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Capsule().fill(palette.hairline.color)
                    .overlay(alignment: isOn ? .trailing : .leading) {
                        LightDisc(diameter: 24, warmth: 0.5, level: isOn ? 1 : 0).padding(4)
                    }
                    .frame(width: 54, height: 32)
                    .animation(environment.motion(Motion.settle), value: isOn)
            }
            .frame(minHeight: 56)
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(detail ?? "")
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
        .accessibilityAction(.default, flip)
    }

    private func flip() {
        isOn.toggle()
        haptics?.tick()
    }
}

/// A few alternatives as words. The chosen one is at full strength with a point of light under it.
struct WordChoice<Option: Hashable & Identifiable>: View {
    var options: [Option]
    @Binding var selection: Option
    /// Keeps to one line however large the text, for choices that scroll sideways.
    var isLine = false
    var title: (Option) -> String

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @Environment(\.dynamicTypeSize) private var typeSize
    @Namespace private var line

    var body: some View {
        let layout = typeSize.isAccessibilitySize && !isLine
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Metrics.choiceGap))
        layout {
            ForEach(options) { option in
                Button {
                    guard option != selection else { return }
                    haptics?.tick()
                    withAnimation(environment.motion(Motion.settle)) { selection = option }
                } label: {
                    Text(title(option))
                        .textStyle(.body)
                        .foregroundStyle(option == selection ? palette.text.color : palette.textQuiet.color)
                        .frame(minHeight: Metrics.target)
                        .overlay(alignment: .bottom) {
                            if option == selection {
                                Circle().fill(palette.text.color).frame(width: 4, height: 4)
                                    .matchedGeometryEffect(id: "point", in: line)
                            }
                        }
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(option == selection ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview("Controls") {
    @Previewable @State var isOn = true
    @Previewable @State var text = "Read ten pages"
    @Previewable @State var choice = HabitDraft.Rhythm.daily
    VStack(spacing: 24) {
        LineTextField(prompt: "Name", text: $text)
        WordChoice(options: HabitDraft.Rhythm.allCases, selection: $choice) { $0.rawValue }
        LightToggle(title: "Haptics", detail: "A tap when a light comes on", isOn: $isOn)
        Button("Add this habit") {}.buttonStyle(PrimaryButtonStyle())
        Button("Keep it") {}.buttonStyle(TextButtonStyle())
    }
    .padding()
    .frame(maxHeight: .infinity)
    .background(Palette.dark.ground.color)
}
