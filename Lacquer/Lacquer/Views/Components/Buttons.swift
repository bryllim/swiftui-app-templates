import SwiftUI

/// Gives a little under the finger. A finger that has swiped across has not pressed anything.
struct PressStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { TouchTrail.shared.tap { configuration.trigger() } } label: { configuration.label }.buttonStyle(Give())
    }

    private struct Give: ButtonStyle {
        @Environment(\.self) private var environment
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .opacity(configuration.isPressed ? 0.62 : 1)
                .scaleEffect(configuration.isPressed && !environment.accessibilityReduceMotion ? 0.95 : 1)
                .animation(environment.motion(Motion.press), value: configuration.isPressed)
        }
    }
}

/// The one thing a screen most wants you to do.
struct PrimaryButton: View {
    var title: String
    var action: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            Text(title).type(.button).foregroundStyle(palette.ground).padding(.horizontal, 28).padding(.vertical, 15)
                .frame(minHeight: 52).background(palette.ink, in: .capsule)
        }
        .buttonStyle(PressStyle())
    }
}

/// A round play or pause button, solid because it is the main one.
struct PlayButton: View {
    var isPlaying = false
    var name: String
    var size: CGFloat = 60
    var action: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            IconView(isPlaying ? .pause : .play, size: size * 0.50).foregroundStyle(palette.ground)
                .frame(width: size, height: size).background(palette.ink, in: .circle)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(name)
    }
}

struct IconButton: View {
    var icon: Icon
    var name: String
    var size: CGFloat = 24
    var isDim = false
    var action: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            IconView(icon, size: size).foregroundStyle(isDim ? palette.quiet : palette.ink)
                .frame(minWidth: 44, minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(name)
    }
}

/// A lesser action, as plain words.
struct WordButton: View {
    var title: String
    var action: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            Text(title).type(.button).foregroundStyle(palette.ink).underline(color: palette.faint).frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(PressStyle())
    }
}

/// One line of a sheet that does something: an icon if it has one, words, and a tick if it is the one in use.
struct ActionRow: View {
    var icon: Icon?
    var title: String
    var detail: String?
    var isChosen = false
    var action: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if let icon { IconView(icon, size: 22).foregroundStyle(palette.quiet) }
                Text(title).type(.body).foregroundStyle(palette.ink)
                Spacer(minLength: 0)
                if let detail { Text(detail).type(.figure).foregroundStyle(palette.quiet) }
                if isChosen { IconView(.check, size: 20).foregroundStyle(palette.ink) }
            }
            .multilineTextAlignment(.leading).padding(.vertical, 8).frame(minHeight: 54).contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .overlay(alignment: .bottom) { Hairline() }
    }
}

struct Hairline: View {
    @Environment(\.palette) private var palette
    var body: some View { Rectangle().fill(palette.faint).frame(height: 0.5).accessibilityHidden(true) }
}

/// The last thing done, and the way to take it back. It takes up no room when there is nothing to take back.
struct UndoBar: View {
    var undo: UndoViewModel
    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    var body: some View {
        ZStack {
            if let offer = undo.offer {
                HStack(spacing: 18) {
                    Text(offer.text).type(.label).lineLimit(2)
                    Button { undo.undo() } label: { Text("Undo").type(.button).frame(minHeight: 48).contentShape(.rect) }.buttonStyle(PressStyle())
                }
                .foregroundStyle(palette.ground)
                .padding(.horizontal, 22)
                .background(palette.ink, in: .capsule)
                .padding(.horizontal, StageLayout.margin).padding(.vertical, 8)
                .id(offer.id)
                .transition(.blurFade)
                .accessibilityElement(children: .contain)
            }
        }
        .animation(environment.motion(Motion.fade), value: undo.offer?.id)
    }
}
