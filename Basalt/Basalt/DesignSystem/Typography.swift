import SwiftUI

/// Named text styles. The system face throughout: compressed and light where it tells the time,
/// its ordinary width where it is read.
enum TextStyle: CaseIterable, Sendable {
    /// Names large enough to choose from, and the first line of a finished session.
    case display
    case title
    case body
    case bodyStrong
    case caption

    struct Spec: Sendable {
        var size: CGFloat
        var weight: Font.Weight
        var width = Font.Width.standard
        var tracking: CGFloat
        var relativeTo: Font.TextStyle
        /// Past this a style would push away what it belongs to, or outgrow the one above it.
        var maximum: CGFloat
    }

    var spec: Spec {
        switch self {
        case .display: Spec(size: 44, weight: .light, width: .compressed, tracking: 0, relativeTo: .largeTitle, maximum: 66)
        case .title: Spec(size: 22, weight: .regular, tracking: -0.3, relativeTo: .title2, maximum: 44)
        case .body: Spec(size: 17, weight: .regular, tracking: -0.2, relativeTo: .body, maximum: 36)
        case .bodyStrong: Spec(size: 17, weight: .medium, tracking: -0.2, relativeTo: .body, maximum: 34)
        case .caption: Spec(size: 14, weight: .regular, tracking: -0.05, relativeTo: .footnote, maximum: 30)
        }
    }
}

private struct TextStyleModifier: ViewModifier {
    private let spec: TextStyle.Spec
    @ScaledMetric private var size: CGFloat
    @Environment(\.isOutlined) private var isOutlined

    init(_ style: TextStyle) {
        spec = style.spec
        _size = ScaledMetric(wrappedValue: style.spec.size, relativeTo: style.spec.relativeTo)
    }

    func body(content: Content) -> some View {
        Group {
            if isOutlined { content.modifier(WordOutline()) } else { content }
        }
        .font(.system(size: min(size, spec.maximum), weight: spec.weight).width(spec.width))
        .tracking(spec.tracking)
    }
}

private struct TimeStyleModifier: ViewModifier {
    var size: CGFloat
    @Environment(\.isOutlined) private var isOutlined

    func body(content: Content) -> some View {
        Group {
            if isOutlined { content.modifier(TimeOutline(size: size)) } else { content }
        }
        .font(.system(size: size, weight: .thin).width(.compressed).monospacedDigit())
        .tracking(-size * 0.008)
        .lineLimit(1)
        .fixedSize()
    }
}

extension View {
    func textStyle(_ style: TextStyle) -> some View { modifier(TextStyleModifier(style)) }

    /// The time. It is sized by the screen and not by the text setting, because it already
    /// fills the width. At this size the thinnest strokes are still seven points wide.
    func timeStyle(size: CGFloat) -> some View { modifier(TimeStyleModifier(size: size)) }

    /// The thin shadow of something lying on the sand, thrown the same way as every ridge's.
    func layOnSand(_ palette: Palette, depth: CGFloat = 0.7) -> some View {
        shadow(color: palette.shadow.color, radius: depth * 1.1, x: depth * 1.25, y: depth)
    }
}
