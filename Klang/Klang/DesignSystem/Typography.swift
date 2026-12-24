import SwiftUI

/// Named text styles. One family, the system's, at two widths: expanded for numerals and the few display words,
/// standard for everything that is read. Figures are tabular wherever they stand in a column or change in place.
///
/// Sizes are at the default Dynamic Type setting; `ceiling` is how far they may grow, since a 120 pt numeral does
/// not need to triple to be readable.
struct TypeStyle: Sendable {
    let size: CGFloat
    var weight: Font.Weight = .regular
    var isExpanded = false
    var isTabular = true
    /// In thousandths of an em.
    var tracking: CGFloat = 0
    var leading: CGFloat = 0
    var relativeTo: Font.TextStyle = .body
    var ceiling: CGFloat = 3

    /// The name of today's session.
    static let display = TypeStyle(size: 38, weight: .bold, isExpanded: true, tracking: -22, relativeTo: .largeTitle, ceiling: 1.35)
    static let title = TypeStyle(size: 25, weight: .bold, isExpanded: true, tracking: -14, relativeTo: .title, ceiling: 1.6)
    /// The reading on a gauge.
    static let reading = TypeStyle(size: 46, weight: .bold, isExpanded: true, tracking: -30, relativeTo: .largeTitle, ceiling: 1.12)
    /// The same size for values picked from a few, side by side.
    static let choice = TypeStyle(size: 46, weight: .bold, isExpanded: true, isTabular: false, tracking: -30, relativeTo: .largeTitle, ceiling: 1.12)
    static let figure = TypeStyle(size: 19, weight: .semibold, isExpanded: true, tracking: -8, relativeTo: .title3, ceiling: 1.8)
    /// The same for a number on its own, where a tabular 1 would leave a hole.
    static let total = TypeStyle(size: 19, weight: .semibold, isExpanded: true, isTabular: false, tracking: -8, relativeTo: .title3, ceiling: 1.8)
    static let tab = TypeStyle(size: 14, weight: .semibold, isExpanded: true, tracking: -4, relativeTo: .subheadline, ceiling: 1.6)

    static let row = TypeStyle(size: 21, weight: .medium, tracking: -10, relativeTo: .title3, ceiling: 2)
    static let body = TypeStyle(size: 17, leading: 3, relativeTo: .body)
    static let strong = TypeStyle(size: 17, weight: .medium, leading: 2, relativeTo: .body)
    static let button = TypeStyle(size: 17, weight: .semibold, relativeTo: .body, ceiling: 2)
    static let label = TypeStyle(size: 15, leading: 2, relativeTo: .subheadline)
    static let labelStrong = TypeStyle(size: 15, weight: .medium, leading: 2, relativeTo: .subheadline)
    static let small = TypeStyle(size: 13, leading: 1, relativeTo: .footnote)

    /// `scale` multiplies the nominal size.
    func font(scale: CGFloat = 1) -> Font { Self.font(size: size * scale, weight: weight, isExpanded: isExpanded, isTabular: isTabular) }

    static func font(size: CGFloat, weight: Font.Weight = .bold, isExpanded: Bool = true, isTabular: Bool = true) -> Font {
        let font = Font.system(size: size, weight: weight).width(isExpanded ? .expanded : .standard)
        return isTabular ? font.monospacedDigit() : font
    }
}

private struct TypeModifier: ViewModifier {
    let style: TypeStyle
    @ScaledMetric private var scale: CGFloat

    init(style: TypeStyle) {
        self.style = style
        _scale = ScaledMetric(wrappedValue: 1, relativeTo: style.relativeTo)
    }

    func body(content: Content) -> some View {
        let factor = min(scale, style.ceiling)
        content
            .font(style.font(scale: factor))
            .tracking(style.tracking / 1000 * style.size * factor)
            .lineSpacing(style.leading)
    }
}

extension View {
    func type(_ style: TypeStyle) -> some View { modifier(TypeModifier(style: style)) }
}
