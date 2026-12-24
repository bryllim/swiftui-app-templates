import CoreText
import OSLog
import SwiftUI

/// The one family, addressed by the PostScript name of its variable file.
enum Typeface {
    static let name = "HankenGrotesk-Regular"
    static let fileName = "HankenGrotesk"
}

/// One exact cut of the variable font. Its figures all share a width, so amounts line up as they are.
struct FontCut: Hashable, Sendable {
    var size: CGFloat
    var weight: CGFloat
}

/// Registers the bundled font and builds cuts from its weight axis.
@MainActor
enum FontBook {
    private static let log = Logger(subsystem: "com.bryllim.templates.pearl", category: "fonts")
    private static var fonts: [FontCut: CTFont] = [:]

    /// Call before the first view draws. Safe to call again, as previews do.
    static func register() {
        let urls = [Bundle.main.url(forResource: Typeface.fileName, withExtension: "ttf")].compactMap { $0 }
        CTFontManagerRegisterFontURLs(urls as CFArray, .process, true, nil)
        guard !isInstalled else { return }
        log.fault("\(Typeface.name, privacy: .public) did not load; text will fall back to the system font")
        assertionFailure("Missing font \(Typeface.name)")
    }

    /// Core Text quietly swaps in another font when a name is unknown, so compare what came back.
    static var isInstalled: Bool {
        let font = CTFontCreateWithName(Typeface.name as CFString, 12, nil)
        return CTFontCopyPostScriptName(font) as String == Typeface.name
    }

    static func font(_ cut: FontCut) -> Font { Font(coreTextFont(cut)) }

    static func coreTextFont(_ cut: FontCut) -> CTFont {
        if let cached = fonts[cut] { return cached }
        // An OpenType axis tag is four ASCII letters packed into an integer.
        let weight = "wght".utf8.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        let attributes: [CFString: Any] = [
            kCTFontNameAttribute: Typeface.name,
            kCTFontVariationAttribute: [NSNumber(value: weight): cut.weight]
        ]
        let descriptor = CTFontDescriptorCreateWithAttributes(attributes as CFDictionary)
        let font = CTFontCreateWithFontDescriptor(descriptor, cut.size, nil)
        fonts[cut] = font
        return font
    }

    static func width(of text: String, in cut: FontCut) -> CGFloat {
        let attributes = [kCTFontAttributeName: coreTextFont(cut)] as CFDictionary
        guard let string = CFAttributedStringCreate(nil, text as CFString, attributes) else { return 0 }
        return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(string), nil, nil, nil))
    }
}

/// Named text styles. Sizes are for the default setting and scale with Dynamic Type.
enum TypeStyle: CaseIterable, Sendable {
    /// Screen names, and the line under the pearl when a screen has nothing to show.
    case title
    /// Sections inside a screen.
    case heading
    /// The amount being typed.
    case entry
    case body
    /// Row titles and field text.
    case label
    /// Amounts in rows.
    case amount
    case button
    case caption
    /// Names under icons in a grid.
    case small

    var cut: FontCut {
        switch self {
        case .title: FontCut(size: 30, weight: 480)
        case .heading: FontCut(size: 19, weight: 520)
        case .entry: FontCut(size: 68, weight: 430)
        case .body: FontCut(size: 17, weight: 400)
        case .label, .amount: FontCut(size: 17, weight: 440)
        case .button: FontCut(size: 17, weight: 560)
        case .caption: FontCut(size: 14, weight: 430)
        case .small: FontCut(size: 12, weight: 460)
        }
    }

    var tracking: CGFloat {
        switch self {
        case .title: -0.6
        case .heading: -0.2
        case .entry: -2
        case .body, .label, .amount, .button: -0.1
        case .caption, .small: 0
        }
    }

    var lineSpacing: CGFloat {
        switch self {
        case .title, .heading, .entry: 0
        case .body: 4
        default: 2
        }
    }

    var relativeTo: Font.TextStyle {
        switch self {
        case .title, .entry: .largeTitle
        case .heading: .title3
        case .amount, .label, .button, .body: .body
        case .caption: .footnote
        case .small: .caption2
        }
    }
}

private struct TypeStyleModifier: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let style: TypeStyle
    private let maximumScale: CGFloat

    init(style: TypeStyle, maximumScale: CGFloat) {
        self.style = style
        self.maximumScale = maximumScale
        _size = ScaledMetric(wrappedValue: style.cut.size, relativeTo: style.relativeTo)
    }

    func body(content: Content) -> some View {
        var cut = style.cut
        cut.size = min(size, cut.size * maximumScale)
        return content
            .font(FontBook.font(cut))
            .tracking(style.tracking)
            .lineSpacing(style.lineSpacing)
    }
}

extension View {
    /// Applies a named style. Cap the scale only where there is truly no room to grow.
    func typeStyle(_ style: TypeStyle, maximumScale: CGFloat = .infinity) -> some View {
        modifier(TypeStyleModifier(style: style, maximumScale: maximumScale))
    }
}
