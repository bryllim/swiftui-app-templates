import CoreText
import SwiftUI

/// Named text styles. One family, Barlow, drawn from the lettering on Californian road signs and plates.
enum TextStyle: CaseIterable, Sendable {
    /// Days to go, or the time to leave.
    case display
    case title
    /// Large times and counts.
    case figure
    case heading
    case body
    case bodyStrong
    case caption
    case captionStrong
    /// Labels on rulers.
    case small

    struct Spec: Sendable {
        var face: Typeface
        var size: CGFloat
        var tracking: CGFloat
        /// Extra space between lines, on top of the font's own.
        var leading: CGFloat
        var relativeTo: Font.TextStyle
        /// Display type is already large, and past this it would push everything else away. The smaller styles
        /// stop at over twice their size, where words still fit on a line and a title still outranks its details.
        var maximum: CGFloat = .infinity
    }

    var spec: Spec {
        switch self {
        case .display: Spec(face: .medium, size: 92, tracking: -4.2, leading: 0, relativeTo: .largeTitle, maximum: 112)
        case .title: Spec(face: .medium, size: 28, tracking: -0.7, leading: 0, relativeTo: .title, maximum: 44)
        case .figure: Spec(face: .medium, size: 24, tracking: -0.6, leading: 0, relativeTo: .title2, maximum: 40)
        case .heading: Spec(face: .medium, size: 21, tracking: -0.4, leading: 0, relativeTo: .headline, maximum: 40)
        case .body: Spec(face: .regular, size: 17, tracking: -0.1, leading: 2, relativeTo: .body, maximum: 40)
        case .bodyStrong: Spec(face: .medium, size: 17, tracking: -0.15, leading: 1, relativeTo: .body, maximum: 40)
        case .caption: Spec(face: .regular, size: 15, tracking: 0, leading: 1, relativeTo: .footnote, maximum: 34)
        case .captionStrong: Spec(face: .medium, size: 15, tracking: -0.05, leading: 1, relativeTo: .footnote, maximum: 34)
        case .small: Spec(face: .regular, size: 13, tracking: 0.05, leading: 0, relativeTo: .caption2, maximum: 20)
        }
    }
}

enum Typeface: String, CaseIterable, Sendable {
    case regular = "Barlow-Regular"
    case medium = "Barlow-Medium"

    /// Figures share a width, so that times line up and counts do not jitter.
    private static var tabularFigures: [CFString: Any] {
        [kCTFontFeatureTypeIdentifierKey: kNumberSpacingType, kCTFontFeatureSelectorIdentifierKey: kMonospacedNumbersSelector]
    }

    func font(size: CGFloat) -> CTFont {
        let attributes: [CFString: Any] = [kCTFontNameAttribute: rawValue, kCTFontFeatureSettingsAttribute: [Self.tabularFigures]]
        return CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes(attributes as CFDictionary), size, nil)
    }

    /// CoreText hands back a system font when a name is unknown. Comparing names is the only way to notice.
    var isAvailable: Bool {
        CTFontCopyPostScriptName(CTFontCreateWithName(rawValue as CFString, 12, nil)) as String == rawValue
    }
}

private struct TextStyleModifier: ViewModifier {
    private let spec: TextStyle.Spec
    @ScaledMetric private var size: CGFloat

    init(_ style: TextStyle) {
        spec = style.spec
        _size = ScaledMetric(wrappedValue: style.spec.size, relativeTo: style.spec.relativeTo)
    }

    func body(content: Content) -> some View {
        let shown = min(size, spec.maximum)
        content
            .font(Font(spec.face.font(size: shown)))
            .tracking(spec.tracking * shown / spec.size)
            // Large type needs less air between lines, not proportionally more.
            .lineSpacing(spec.leading * min(shown / spec.size, 1.4))
    }
}

extension View {
    func textStyle(_ style: TextStyle) -> some View { modifier(TextStyleModifier(style)) }
}
