import SwiftUI

/// Gives a little under the finger.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(Motion.tap, value: configuration.isPressed)
    }
}

/// The one thing a screen wants done, at full strength: a solid bar with its corners cut.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.bodyStrong)
            // With nothing to press it is only a line of text, and still has to be read.
            .foregroundStyle((isEnabled ? palette.onFill : palette.textQuiet).color)
            .padding(.vertical, 17)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background { CutRectangle(corner: 11).fill((isEnabled ? palette.fill : palette.hairline).color) }
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(Motion.tap, value: configuration.isPressed)
            .contentShape(.rect)
    }
}

/// The one large line on a screen.
struct Headline: View {
    private let text: String
    @Environment(\.palette) private var palette

    init(_ text: String) { self.text = text }

    var body: some View {
        // Tight tracking also draws in the space after the last letter, and `Text` then trims the letter itself. A
        // hair space gives it something else to trim.
        Text(text + "\u{200A}\u{200A}").textStyle(.headline).foregroundStyle(palette.text.color)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isHeader)
    }
}

/// An icon with a full-size target around it.
struct IconButton: View {
    var icon: Icon
    var label: String
    var action: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            IconView(icon)
                .foregroundStyle(palette.text.color)
                .frame(minWidth: Metrics.target, minHeight: Metrics.target)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

extension View {
    /// Lets a page dissolve as it passes under the crown, below the space the page itself is laid out in.
    func fadesUnderCrown() -> some View {
        mask {
            Color.black
                .ignoresSafeArea(edges: .top)
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 44).offset(y: 44)
                }
        }
    }
}
