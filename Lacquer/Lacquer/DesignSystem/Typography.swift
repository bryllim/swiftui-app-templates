import CoreText
import SwiftUI

/// Named type styles. One family, Bricolage Grotesque, used along its width and optical size axes:
/// large and narrow for titles, small and at its normal width for reading.
struct TypeStyle: Sendable, Hashable {
    var size: Double
    var weight: Double
    /// The width axis, 75 to 100.
    var width: Double = 100
    var isTabular = false
    var relativeTo: Font.TextStyle
    /// In thousandths of an em.
    var tracking: Double = 0
    /// Large type grows less, so it still fits a phone at the accessibility sizes.
    var ceiling: Double = 2.4

    /// The name of the record facing you.
    static let display = TypeStyle(size: 50, weight: 420, width: 75, relativeTo: .largeTitle, tracking: -22, ceiling: 1.35)
    /// The name of what is playing.
    static let title = TypeStyle(size: 36, weight: 420, width: 75, relativeTo: .title, tracking: -16, ceiling: 1.45)
    static let heading = TypeStyle(size: 22, weight: 440, width: 82, relativeTo: .title3, tracking: -10, ceiling: 1.8)
    static let nav = TypeStyle(size: 18, weight: 460, width: 88, relativeTo: .headline, tracking: -6, ceiling: 1.5)
    static let body = TypeStyle(size: 16, weight: 420, relativeTo: .body, tracking: -4)
    static let button = TypeStyle(size: 16, weight: 520, relativeTo: .body, tracking: -4, ceiling: 1.8)
    static let label = TypeStyle(size: 14, weight: 440, relativeTo: .footnote)
    /// Times and counts: figures that line up.
    static let figure = TypeStyle(size: 14, weight: 440, isTabular: true, relativeTo: .footnote)
}

enum Typeface {
    static let name = "BricolageGrotesque-96ptExtraBold"

    static func font(_ style: TypeStyle, size: Double) -> Font {
        Font(ctFont(size: size, weight: style.weight, width: style.width, isTabular: style.isTabular))
    }

    /// Builds a font at an exact size. SwiftUI has no way to set a custom variable font's axes,
    /// so this goes through Core Text, which does. The optical size follows the size.
    static func ctFont(size: Double, weight: Double, width: Double, isTabular: Bool = false) -> CTFont {
        var attributes: [CFString: Any] = [
            kCTFontNameAttribute: name,
            kCTFontVariationAttribute: [Axis.weight: weight, Axis.width: width, Axis.optical: min(max(size, 12), 96)]
        ]
        if isTabular {
            attributes[kCTFontFeatureSettingsAttribute] = [[kCTFontOpenTypeFeatureTag: "tnum", kCTFontOpenTypeFeatureValue: 1]]
        }
        return CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes(attributes as CFDictionary), size, nil)
    }

    /// Four-character axis tags, as the numbers Core Text wants.
    private enum Axis {
        static let weight = 0x7767_6874
        static let width = 0x7764_7468
        static let optical = 0x6F70_737A
    }

    /// Core Text swaps in a system font without complaint when a name is unknown, so ask it what it chose.
    static var isAvailable: Bool { CTFontCopyPostScriptName(CTFontCreateWithName(name as CFString, 12, nil)) as String == name }
}

private struct TypeModifier: ViewModifier {
    let style: TypeStyle
    @ScaledMetric private var scale: Double

    init(_ style: TypeStyle) {
        self.style = style
        _scale = ScaledMetric(wrappedValue: 1, relativeTo: style.relativeTo)
    }

    func body(content: Content) -> some View {
        let size = style.size * min(scale, style.ceiling)
        content.font(Typeface.font(style, size: size)).tracking(size * style.tracking / 1000)
    }
}

extension View {
    func type(_ style: TypeStyle) -> some View { modifier(TypeModifier(style)) }
}
