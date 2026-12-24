import SwiftUI

/// A choice between a few words. The chosen one is lit; the rest wait at half strength.
struct ChoiceRow<Option: Hashable & Identifiable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    /// What the choice is about, for VoiceOver.
    var label: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal) { row }.scrollIndicators(.hidden)
        }
        .padding(.horizontal, -Self.reach)
        .sensoryFeedback(Haptic.tick, trigger: selection)
    }

    /// How far each word can be touched to either side. Neighbours meet halfway.
    private static var reach: CGFloat { 12 }

    private var row: some View {
        HStack(spacing: 0) { choices }.choiceGroup(label)
    }

    private var choices: some View {
        ForEach(options) { option in
            let isSelected = option == selection
            Button {
                withAnimation(Motion.touch.animation(reduced: reduceMotion)) { selection = option }
            } label: {
                Text(title(option))
                    .typeStyle(.label)
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(isSelected ? Palette.ink : Palette.inkSoft)
                    .padding(.horizontal, Self.reach)
                    .frame(minWidth: Space.target, minHeight: Space.target)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

extension View {
    /// Names a group of choices for VoiceOver. Goes on the row inside a scroll view, never on the scroll
    /// view: a label there makes the scroll view an element of its own and hides what it holds.
    @ViewBuilder
    func choiceGroup(_ label: String?) -> some View {
        if let label { accessibilityElement(children: .contain).accessibilityLabel(label) } else { self }
    }
}

/// A titled switch.
struct SwitchRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 16) {
                Text(title).typeStyle(.label)
                Spacer(minLength: 0)
                Capsule(style: .circular)
                    .fill(isOn ? Palette.ink : Palette.hairline)
                    .frame(width: 50, height: 30)
                    .overlay(alignment: isOn ? .trailing : .leading) {
                        Circle().fill(isOn ? Palette.onInk : Palette.inkSoft).frame(width: 24, height: 24).padding(3)
                    }
            }
            .frame(minHeight: Space.target)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .motion(.touch, value: isOn)
        .sensoryFeedback(Haptic.key, trigger: isOn)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

/// A single line of text on a rule, with an optional icon in front.
struct InputField: View {
    let prompt: String
    @Binding var text: String
    var icon: IconName?
    var submitLabel: SubmitLabel = .done
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 12) {
            if let icon { Icon(icon, size: 20).foregroundStyle(Palette.inkSoft) }
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Palette.inkSoft))
                .textFieldStyle(.plain)
                .typeStyle(.label)
                .foregroundStyle(Palette.ink)
                .tint(Palette.ink)
                .submitLabel(submitLabel)
                .focused(isFocused)
            if !text.isEmpty, isFocused.wrappedValue {
                IconButton(.close, label: "Clear \(prompt.lowercased())") { text = "" }
                    .foregroundStyle(Palette.inkSoft)
            }
        }
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) {
            Rectangle().fill(isFocused.wrappedValue ? Palette.ink : Palette.hairline).frame(height: 1)
        }
        .contentShape(Rectangle())
        .onTapGesture { isFocused.wrappedValue = true }
        .motion(.touch, value: isFocused.wrappedValue)
    }
}

#Preview("Controls") {
    @Previewable @State var option = AppTab.home
    @Previewable @State var paid = true
    @Previewable @State var text = "Coffee"
    @Previewable @FocusState var focused: Bool
    VStack(alignment: .leading, spacing: 24) {
        ChoiceRow(options: AppTab.allCases, selection: $option, title: \.title)
        SwitchRow(title: "Paid for May", isOn: $paid)
        InputField(prompt: "Note", text: $text, icon: .pencil, isFocused: $focused)
    }
    .padding(24)
    .foregroundStyle(Palette.ink)
    .background(Palette.ground)
}
