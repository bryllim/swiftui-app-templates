import SwiftUI

/// The one main action on a screen, at full strength. It lies on the sand and throws the same shadow
/// as everything else there.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.isOutlined) private var isOutlined

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(isOutlined ? 0 : 1)
            .textStyle(.bodyStrong)
            .lineLimit(1)
            .foregroundStyle(palette.onFill.color)
            .padding(.horizontal, 30)
            .padding(.vertical, 12)
            .frame(minWidth: 148, minHeight: 56)
            .fixedSize(horizontal: true, vertical: false)
            .background {
                if isOutlined {
                    Capsule().fill(MarkStyle(strength: 0.8))
                } else {
                    Capsule().fill(palette.fill.color)
                        .shadow(color: palette.shadow.color, radius: configuration.isPressed ? 2 : 7,
                                x: configuration.isPressed ? 1 : 6, y: configuration.isPressed ? 1 : 5)
                }
            }
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(environment.motion(Motion.tap), value: configuration.isPressed)
    }
}

/// Everything else you can press: words alone.
struct TextButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.body)
            .foregroundStyle(palette.text.color)
            .padding(.horizontal, Metrics.medium)
            .frame(minHeight: Metrics.target)
            .contentShape(.rect)
            .opacity(configuration.isPressed || !isEnabled ? 0.5 : 1)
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
            IconView(icon, size: 24)
                .foregroundStyle(palette.mark.color)
                .layOnSand(palette)
                .frame(minWidth: Metrics.target, minHeight: Metrics.target)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}
