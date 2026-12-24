import CoreText
import SwiftUI

/// Named type styles. One family, Instrument Sans. Nearly everything is `label`; the few large sizes
/// are set tight and a little condensed on the width axis.
struct TypeStyle: Sendable, Hashable {
    var size: Double
    var weight: Double
    /// The width axis, 75 to 100.
    var width: Double = 100
    var isTabular = false
    var relativeTo: Font.TextStyle
    /// In thousandths of an em.
    var tracking: Double = 0
    /// Line height as a multiple of size.
    var leading: Double = 1.3
    /// Large type grows less, so it still fits a phone at the accessibility sizes.
    var ceiling: Double = 2.4

    /// An object's name on its own page.
    static let display = TypeStyle(size: 66, weight: 400, width: 88, relativeTo: .largeTitle, tracking: -46, leading: 0.9, ceiling: 1.2)
    /// The categories, and the title of a screen.
    static let word = TypeStyle(size: 42, weight: 400, width: 90, relativeTo: .largeTitle, tracking: -38, leading: 0.98, ceiling: 1.3)
    static let heading = TypeStyle(size: 22, weight: 400, width: 96, relativeTo: .title3, tracking: -20, leading: 1.2, ceiling: 1.8)
    static let body = TypeStyle(size: 15, weight: 400, relativeTo: .body, tracking: -4, leading: 1.45)
    static let button = TypeStyle(size: 15, weight: 500, relativeTo: .body, tracking: -6, ceiling: 2)
    static let label = TypeStyle(size: 13, weight: 500, relativeTo: .footnote, tracking: -2, leading: 1.35)
    /// Prices, dates and counts: `label` with figures that line up.
    static let figure = TypeStyle(size: 13, weight: 500, isTabular: true, relativeTo: .footnote, tracking: -2, leading: 1.35)
}

enum Typeface {
    static let name = "InstrumentSans-Regular"

    /// Builds a font at an exact size. SwiftUI has no way to set a custom variable font's axes,
    /// so this goes through Core Text, which does.
    static func font(_ style: TypeStyle, size: Double) -> Font { Font(ctFont(style, size: size)) }

    static func ctFont(_ style: TypeStyle, size: Double) -> CTFont {
        var attributes: [CFString: Any] = [
            kCTFontNameAttribute: name,
            kCTFontVariationAttribute: [Axis.weight: style.weight, Axis.width: style.width]
        ]
        if style.isTabular {
            attributes[kCTFontFeatureSettingsAttribute] = [[kCTFontOpenTypeFeatureTag: "tnum", kCTFontOpenTypeFeatureValue: 1]]
        }
        return CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes(attributes as CFDictionary), size, nil)
    }

    /// Four-character axis tags, as the numbers Core Text wants.
    private enum Axis {
        static let weight = 0x7767_6874
        static let width = 0x7764_7468
    }

    /// Registers the bundled file. False when the family still resolves to something else:
    /// Core Text swaps in a system font without complaint, so ask it what it chose.
    @discardableResult
    static func register(in bundle: Bundle = .main) -> Bool {
        if let url = bundle.url(forResource: "InstrumentSans-Variable", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return isAvailable
    }

    static var isAvailable: Bool { CTFontCopyPostScriptName(CTFontCreateWithName(name as CFString, 12, nil)) as String == name }
}

private struct TypeModifier: ViewModifier {
    let style: TypeStyle
    @ScaledMetric private var scale: Double
    @Environment(\.isStandIn) private var isStandIn

    init(_ style: TypeStyle) {
        self.style = style
        _scale = ScaledMetric(wrappedValue: 1, relativeTo: style.relativeTo)
    }

    func body(content: Content) -> some View {
        let size = style.size * min(scale, style.ceiling)
        content
            .font(Typeface.font(style, size: size))
            .tracking(size * style.tracking / 1000)
            // The family's own line box is about 1.2 em; add only what is missing.
            .lineSpacing(max(size * (style.leading - 1.2), 0))
            .modifier(BarForWords(size: size, isOn: isStandIn))
    }
}

/// A hairline bar in place of each line of words, in exactly the room the words would take.
private struct BarForWords: ViewModifier {
    let size: Double
    let isOn: Bool

    func body(content: Content) -> some View {
        content.opacity(isOn ? 0 : 1).overlay { if isOn { Bars(size: size).fill(.pale) } }
    }

    private struct Bars: Shape {
        let size: Double

        func path(in rect: CGRect) -> Path {
            let lines = max((rect.height / (size * 1.3)).rounded(), 1), step = rect.height / lines, weight = min(size * 0.1 + 1.6, 6)
            return Path { path in
                for line in 0..<Int(lines) {
                    // The last of several lines stops short, as writing does.
                    let width = lines > 1 && line == Int(lines) - 1 ? rect.width * 0.6 : rect.width
                    path.addRect(CGRect(x: rect.minX, y: rect.minY + (Double(line) + 0.54) * step - weight / 2, width: width, height: weight))
                }
            }
        }
    }
}

/// Goes on a single `Text`. Each one becomes its own bar while a page loads.
extension View {
    func type(_ style: TypeStyle) -> some View { modifier(TypeModifier(style)) }
}

/// Large type that may wrap. `Text` will not set lines closer than the font's own line box, and
/// large sizes need them closer, so words are laid out here with real leading.
struct DisplayText: View {
    private let text: String
    private let style: TypeStyle
    private let alignment: HorizontalAlignment
    @ScaledMetric private var scale: Double
    @Environment(\.isStandIn) private var isStandIn

    init(_ text: String, style: TypeStyle = .word, alignment: HorizontalAlignment = .leading) {
        self.text = text
        self.style = style
        self.alignment = alignment
        _scale = ScaledMetric(wrappedValue: 1, relativeTo: style.relativeTo)
    }

    var body: some View {
        let size = style.size * min(scale, style.ceiling)
        TightLines(leading: size * style.leading, space: size * 0.22, alignment: alignment) {
            ForEach(Array(text.split(separator: " ").enumerated()), id: \.offset) { _, word in
                Text(word)
                    .font(Typeface.font(style, size: size))
                    .tracking(size * style.tracking / 1000)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .modifier(BarForWords(size: size, isOn: isStandIn))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct TightLines: Layout {
    var leading: Double
    var space: Double
    var alignment: HorizontalAlignment

    private struct Line { var items: [(index: Int, size: CGSize)] = [], width = 0.0 }

    private func lines(_ subviews: Subviews, width: Double) -> [Line] {
        var lines = [Line()]
        for index in subviews.indices {
            var size = subviews[index].sizeThatFits(.unspecified)
            if size.width > width { size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            let last = lines.count - 1
            let needed = lines[last].items.isEmpty ? size.width : lines[last].width + space + size.width
            if needed > width, !lines[last].items.isEmpty {
                lines.append(Line(items: [(index, size)], width: size.width))
            } else {
                lines[last].items.append((index, size))
                lines[last].width = needed
            }
        }
        return lines
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = lines(subviews, width: proposal.width ?? .infinity)
        let box = lines.first?.items.map(\.size.height).max() ?? 0
        return CGSize(width: lines.map(\.width).max() ?? 0, height: box + leading * Double(lines.count - 1))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (row, line) in lines(subviews, width: bounds.width).enumerated() {
            var x = switch alignment {
            case .center: bounds.midX - line.width / 2
            case .trailing: bounds.maxX - line.width
            default: bounds.minX
            }
            for item in line.items {
                subviews[item.index].place(at: CGPoint(x: x, y: bounds.minY + Double(row) * leading), proposal: ProposedViewSize(item.size))
                x += item.size.width + space
            }
        }
    }
}
