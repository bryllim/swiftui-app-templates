import SwiftUI

private struct PassKey: EnvironmentKey { static let defaultValue = 0.5 }

private extension EnvironmentValues {
    /// Where the light is on its way over the page, 0 before its left side and 1 beyond its right.
    var pass: Double {
        get { self[PassKey.self] }
        set { self[PassKey.self] = newValue }
    }
}

extension View {
    /// Marks a page made of bars as one that is waiting. Nothing shows for the first 0.3 seconds, because most loads are
    /// over by then; after that one slow light crosses it, as when a cloud leaves the sun. VoiceOver hears `label` once.
    func waiting(_ label: String) -> some View { modifier(Waiting(label: label)) }
}

private struct Waiting: ViewModifier {
    var label: String

    @State private var isSlow = false
    @State private var pass = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .environment(\.pass, reduceMotion ? 0.5 : pass)
            .environment(\.showsBars, isSlow)
            .task {
                try? await Task.sleep(for: .milliseconds(300))
                withAnimation(.easeOut(duration: 0.5)) { isSlow = true }
                if !reduceMotion { withAnimation(.linear(duration: 3.6).repeatForever(autoreverses: false)) { pass = 1 } }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
    }
}

private struct ShowsBarsKey: EnvironmentKey { static let defaultValue = true }

private extension EnvironmentValues {
    var showsBars: Bool {
        get { self[ShowsBarsKey.self] }
        set { self[ShowsBarsKey.self] = newValue }
    }
}

/// Holds the place of something that has not arrived. It fills whatever it is laid over.
struct Bar: View {
    /// How much of the width it takes.
    var share = 1.0
    var rounding: CGFloat = 5

    @Environment(\.ink) private var ink
    @Environment(\.pass) private var pass
    @Environment(\.showsBars) private var isShown

    var body: some View {
        GeometryReader { geometry in
            let frame = geometry.frame(in: .global)
            RoundedRectangle(cornerRadius: rounding)
                .fill(ink.color.opacity(0.14))
                .overlay { Light(pass: pass, left: frame.minX, colour: ink.color) }
                .clipShape(.rect(cornerRadius: rounding))
                .frame(width: geometry.size.width * share)
        }
        .opacity(isShown ? 1 : 0)
    }
}

/// The same light for every bar, wherever it is on the screen. Several positions come from one animated number, so the
/// view has to be animatable itself.
private struct Light: View, @preconcurrency Animatable {
    var pass: Double
    var left: CGFloat
    var colour: Color

    private static let wide: CGFloat = 260, reach: CGFloat = 430

    var animatableData: Double {
        get { pass }
        set { pass = newValue }
    }

    var body: some View {
        GeometryReader { _ in
            LinearGradient(colors: [.clear, colour.opacity(0.22), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.wide)
                .offset(x: -Self.wide + (Self.reach + Self.wide) * pass - left)
        }
    }
}

/// A bar in the place of words: laid out as the words themselves, which are never drawn, so it wraps and grows as they do.
struct BarText: View {
    var words: String
    var style: TypeStyle

    init(_ words: String, style: TypeStyle) {
        self.words = words
        self.style = style
    }

    var body: some View {
        Text(words).typeStyle(style).hidden().overlay { Bar().padding(.vertical, 4) }
    }
}
