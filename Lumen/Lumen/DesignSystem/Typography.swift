import CoreText
import SwiftUI

/// Named text styles. One family, light where it is large and regular where it is read.
enum TextStyle: CaseIterable, Sendable {
    /// The name of the habit in the middle of the room.
    case display
    /// Screen and sheet titles.
    case title
    /// Large figures.
    case figure
    case heading
    case body
    case bodyStrong
    case caption
    /// Weekday initials and labels inside charts.
    case small

    struct Spec: Sendable {
        var weight: CGFloat
        var size: CGFloat
        var tracking: CGFloat
        /// Extra space between lines, on top of the font's own.
        var leading: CGFloat
        var relativeTo: Font.TextStyle
        /// Display type is already large; past this it would push everything else away.
        var maximum: CGFloat = .infinity
    }

    var spec: Spec {
        switch self {
        case .display: Spec(weight: 300, size: 38, tracking: -1, leading: -2, relativeTo: .largeTitle, maximum: 56)
        case .title: Spec(weight: 300, size: 30, tracking: -0.6, leading: 0, relativeTo: .title, maximum: 46)
        case .figure: Spec(weight: 300, size: 72, tracking: -3, leading: 0, relativeTo: .largeTitle, maximum: 96)
        case .heading: Spec(weight: 400, size: 20, tracking: -0.25, leading: 1, relativeTo: .headline)
        case .body: Spec(weight: 400, size: 17, tracking: -0.1, leading: 4, relativeTo: .body)
        case .bodyStrong: Spec(weight: 500, size: 17, tracking: -0.15, leading: 1, relativeTo: .body)
        case .caption: Spec(weight: 400, size: 15, tracking: 0, leading: 2, relativeTo: .footnote)
        case .small: Spec(weight: 400, size: 12, tracking: 0.05, leading: 0, relativeTo: .caption2, maximum: 18)
        }
    }
}

enum Typeface: String, CaseIterable, Sendable {
    case figtree = "Figtree-Light"

    /// The name above is the default instance inside the variable font file.
    var postScriptName: String { rawValue }

    /// The variable weight axis, `wght`, as the integer CoreText keys it by.
    private static let weightAxis = 0x7767_6874

    /// Figures share a width so that counts do not jitter as they change.
    private static var tabularFigures: [CFString: Any] { [
        kCTFontFeatureTypeIdentifierKey: kNumberSpacingType,
        kCTFontFeatureSelectorIdentifierKey: kMonospacedNumbersSelector
    ] }

    func font(size: CGFloat, weight: CGFloat) -> CTFont {
        let attributes: [CFString: Any] = [
            kCTFontNameAttribute: postScriptName,
            kCTFontVariationAttribute: [Self.weightAxis: weight],
            kCTFontFeatureSettingsAttribute: [Self.tabularFigures]
        ]
        return CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes(attributes as CFDictionary), size, nil)
    }

    /// CoreText hands back a system font when a name is unknown. Comparing names is
    /// the only way to notice.
    var isAvailable: Bool {
        CTFontCopyPostScriptName(CTFontCreateWithName(postScriptName as CFString, 12, nil)) as String == postScriptName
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
            .font(Font(Typeface.figtree.font(size: shown, weight: spec.weight)))
            .tracking(spec.tracking * shown / spec.size)
            // Large type needs less air between lines, not proportionally more.
            .lineSpacing(spec.leading * min(shown / spec.size, 1.4))
    }
}

extension View {
    func textStyle(_ style: TextStyle) -> some View {
        modifier(TextStyleModifier(style))
    }
}
