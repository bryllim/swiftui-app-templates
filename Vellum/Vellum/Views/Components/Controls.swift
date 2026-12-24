import SwiftUI

/// The one full-strength button on a screen.
struct SolidButtonStyle: ButtonStyle {
    @Shades private var shades
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .typeset(.label)
            .foregroundStyle(shades.onSolid)
            .padding(.horizontal, 22)
            .padding(.vertical, 11)
            .frame(minHeight: 44)
            .background(shades.solid, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1) : 0.28)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

/// Every other button that is made of words.
struct TextButtonStyle: ButtonStyle {
    var isQuiet = false
    @Shades private var shades

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .typeset(.label)
            .foregroundStyle(isQuiet ? shades.soft : shades.strong)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.45 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

struct IconButton: View {
    let glyph: Glyph
    let label: String
    var size: CGFloat = 24
    let action: () -> Void
    @Shades private var shades

    var body: some View {
        Button(action: action) {
            Icon(glyph, size: size)
                .foregroundStyle(shades.strong)
                .frame(minWidth: 48, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(FadeButtonStyle())
        .accessibilityLabel(label)
    }
}

/// Dims under the finger and does nothing else, for things that already have a look of their own.
struct FadeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.5 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

/// Gives under the finger, for a whole sheet.
struct PressButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}
