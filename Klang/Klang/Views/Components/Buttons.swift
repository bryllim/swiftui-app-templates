import SwiftUI

/// The one thing to do on a screen. White on graphite, black on aluminium, and never two at once.
struct PrimaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).type(.button).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 56)
                .padding(.horizontal, 16)
        }
        .buttonStyle(PrimaryStyle())
    }
}

private struct PrimaryStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle((isEnabled ? palette.onAction : palette.inkSoft).color)
            .background((isEnabled ? palette.action : palette.raised).color, in: .rect(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !motion.isReduced ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(motion.press, value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .medium), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

/// Everything secondary: words, and an icon where it helps. No box.
struct TextButton: View {
    let title: String
    var icon: Icon?
    var isQuiet = false
    let action: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { IconView(icon, size: 20) }
                Text(title).type(.strong).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle((isQuiet ? palette.inkSoft : palette.ink).color)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietStyle())
    }
}

/// An icon with 44 pt around it. The label is required because the icon says nothing to VoiceOver.
struct IconButton: View {
    let icon: Icon
    let label: String
    var size: CGFloat = 24
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            IconView(icon, size: size).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(QuietStyle())
        .accessibilityLabel(label)
    }
}

/// For rows, words and icons: they dim while held.
struct QuietStyle: ButtonStyle {
    @Environment(\.motion) private var motion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.45 : 1)
            .animation(motion.press, value: configuration.isPressed)
    }
}

/// Asks once more in place, instead of opening a dialog. Disarms by itself.
struct ConfirmButton: View {
    let title: String
    let question: String
    let action: () -> Void
    @State private var isArmed = false
    @Environment(\.motion) private var motion

    var body: some View {
        TextButton(title: isArmed ? question : title, icon: .trash, isQuiet: !isArmed) {
            if isArmed { action() }
            withAnimation(motion.swap) { isArmed.toggle() }
        }
        .task(id: isArmed) {
            guard isArmed else { return }
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(motion.swap) { isArmed = false }
        }
        .sensoryFeedback(.warning, trigger: isArmed) { _, armed in armed }
    }
}

#Preview("Buttons") {
    VStack(alignment: .leading, spacing: 20) {
        TextButton(title: "Add a lift", icon: .plus) {}
        ConfirmButton(title: "Delete routine", question: "Press again to delete it") {}
        IconButton(icon: .close, label: "Close") {}
        PrimaryButton(title: "Save") {}.disabled(true)
        PrimaryButton(title: "Start") {}
    }
    .padding(20)
    .frame(maxHeight: .infinity)
    .background { Ground() }
}
