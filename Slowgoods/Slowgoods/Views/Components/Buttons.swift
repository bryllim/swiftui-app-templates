import SwiftUI

/// The one loud button on a screen: a full-width black rectangle, white at night.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.motion) private var motion
    @Environment(\.isStandIn) private var isStandIn

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .type(.button)
            .multilineTextAlignment(.center)
            .foregroundStyle(isEnabled ? Tone.ground : .typeSoft)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(isStandIn ? Tone.pale : isEnabled ? .type : .hollow)
            .opacity(configuration.isPressed ? 0.7 : 1)
            // Down in the very next frame, however busy the phone is. Only letting go is eased.
            .animation(configuration.isPressed ? nil : motion(Motion.press), value: configuration.isPressed)
    }
}

/// Words that do something, with a hairline under them.
struct TextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .type(.label)
            .underlined(true)
            .foregroundStyle(.type)
            .opacity(configuration.isPressed ? 0.45 : 1)
            .frame(minHeight: 44)
            .contentShape(.rect)
    }
}

/// Dims a little under the finger. For pictures and whole rows.
struct QuietButtonStyle: ButtonStyle {
    @Environment(\.motion) private var motion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(motion(Motion.press), value: configuration.isPressed)
    }
}

struct IconButton: View {
    let icon: Icon
    let label: String
    let action: () -> Void

    init(_ icon: Icon, label: String, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            IconView(icon, size: 20)
                .foregroundStyle(.type)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityLabel(label)
    }
}

extension View {
    /// The app's one mark for "this one": a line under the words.
    func underlined(_ isOn: Bool) -> some View { modifier(Underline(isOn: isOn)) }
}

private struct Underline: ViewModifier {
    let isOn: Bool
    @Environment(\.isStandIn) private var isStandIn

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) { Rectangle().fill(.type).frame(height: 1).offset(y: 3).opacity(isOn && !isStandIn ? 1 : 0) }
    }
}

#Preview("Buttons") {
    VStack(spacing: 20) {
        Button("Add to bag") {}.buttonStyle(PrimaryButtonStyle())
        Button("Sold out") {}.buttonStyle(PrimaryButtonStyle()).disabled(true)
        Button("Clear filters") {}.buttonStyle(TextButtonStyle())
        IconButton(.close, label: "Close") {}
    }
    .padding()
    .background(.ground)
}
