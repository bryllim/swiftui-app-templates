import CoreText
import SwiftUI

/// Named text styles. Gloock is kept for the words being learned; everything the app itself says is in Figtree.
enum TextStyle: CaseIterable, Sendable {
    /// The one large line on a screen: "18 to review".
    case headline
    /// The name of a sheet.
    case title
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
        /// A figure of fixed width leaves a gap beside a 1, which at this size shows against the margin.
        var isTabular = true
    }

    var spec: Spec {
        switch self {
        case .headline: Spec(weight: 400, size: 44, tracking: -1.8, leading: -4, relativeTo: .largeTitle, maximum: 62, isTabular: false)
        case .title: Spec(weight: 400, size: 28, tracking: -0.9, leading: -1, relativeTo: .title, maximum: 46, isTabular: false)
        case .heading: Spec(weight: 500, size: 20, tracking: -0.35, leading: 1, relativeTo: .headline)
        case .body: Spec(weight: 400, size: 17, tracking: -0.15, leading: 4, relativeTo: .body)
        case .bodyStrong: Spec(weight: 600, size: 17, tracking: -0.2, leading: 1, relativeTo: .body)
        case .caption: Spec(weight: 450, size: 15, tracking: -0.05, leading: 2, relativeTo: .footnote)
        case .small: Spec(weight: 500, size: 12, tracking: 0, leading: 0, relativeTo: .caption2, maximum: 18)
        }
    }
}

enum Typeface: String, CaseIterable, Sendable {
    case figtree = "Figtree-Light"
    case gloock = "Gloock-Regular"

    /// For Figtree the name is the default instance inside the variable font file.
    var postScriptName: String { rawValue }

    /// The variable weight axis, `wght`, as the integer CoreText keys it by.
    private static let weightAxis = 0x7767_6874

    /// Figures share a width so that counts do not jitter as they change.
    private static var tabularFigures: [CFString: Any] { [
        kCTFontFeatureTypeIdentifierKey: kNumberSpacingType,
        kCTFontFeatureSelectorIdentifierKey: kMonospacedNumbersSelector
    ] }

    func font(size: CGFloat, weight: CGFloat = 400, isTabular: Bool = true) -> CTFont {
        var attributes: [CFString: Any] = [kCTFontNameAttribute: postScriptName]
        switch self {
        case .figtree:
            attributes[kCTFontVariationAttribute] = [Self.weightAxis: weight]
            if isTabular { attributes[kCTFontFeatureSettingsAttribute] = [Self.tabularFigures] }
        case .gloock:
            // Gloock has no kana. The system's Mincho is the same idea in another script: high contrast, sharp ends.
            attributes[kCTFontCascadeListAttribute] = ["HiraMinProN-W6", "Georgia"].map {
                CTFontDescriptorCreateWithAttributes([kCTFontNameAttribute: $0] as CFDictionary)
            }
        }
        return CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes(attributes as CFDictionary), size, nil)
    }

    /// CoreText hands back a system font when a name is unknown. Comparing names is the only way to notice.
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
            .font(Font(Typeface.figtree.font(size: shown, weight: spec.weight, isTabular: spec.isTabular)))
            .tracking(spec.tracking * shown / spec.size)
            // Large type needs less air between lines, not proportionally more.
            .lineSpacing(spec.leading * min(shown / spec.size, 1.4))
    }
}

extension View {
    func textStyle(_ style: TextStyle) -> some View { modifier(TextStyleModifier(style)) }
}
