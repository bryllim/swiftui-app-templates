import SwiftUI

/// Everything that can be pressed gives a little and dims.
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .animation(Motion.tap, value: configuration.isPressed)
    }
}

struct IconButton: View {
    var icon: Icon
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            IconView(icon).frame(minWidth: Metrics.target, minHeight: Metrics.target).contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

/// A second way on, for when the first may not work.
struct QuietButton: View {
    var title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).typeStyle(.body).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 48).contentShape(.rect)
        }
        .buttonStyle(PressStyle())
    }
}

/// The one strong button a screen may have: the ink of the moment, with the sky showing through its words.
struct PrimaryButton: View {
    var title: String
    var action: () -> Void

    @Environment(\.ink) private var ink

    var body: some View {
        Button(action: action) {
            Text(title).typeStyle(.button)
                .foregroundStyle(ink.isLight ? Ink.dark : Ink.light)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24).padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(ink.color, in: .rect(cornerRadius: 18))
        }
        .buttonStyle(PressStyle())
    }
}
