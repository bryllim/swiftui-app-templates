import CoreText
import OSLog
import SwiftUI

/// Named text styles in one family: thin where it is huge, regular where it is read.
enum TypeStyle: CaseIterable, Sendable {
    /// The temperature.
    case reading
    /// The same, on a strip in the list of places.
    case place
    /// What an empty or failed screen says.
    case title
    /// Place names.
    case heading
    /// The sentence.
    case sentence
    case body
    case button
    case caption
    /// Hours on the ruler.
    case small

    struct Spec: Sendable {
        var size: CGFloat
        var weight: CGFloat
        var tracking: CGFloat
        var leading: CGFloat
        var relativeTo: Font.TextStyle
        /// Growth stops only where a word of ordinary length would no longer fit across the smallest screen.
        var most: CGFloat = .infinity
    }

    var spec: Spec {
        switch self {
        case .reading: Spec(size: 140, weight: 200, tracking: -7, leading: 0, relativeTo: .largeTitle, most: 168)
        case .place: Spec(size: 54, weight: 220, tracking: -2.4, leading: 0, relativeTo: .largeTitle, most: 80)
        case .title: Spec(size: 28, weight: 330, tracking: -0.5, leading: 1, relativeTo: .title, most: 60)
        case .heading: Spec(size: 19, weight: 480, tracking: -0.2, leading: 0, relativeTo: .title3, most: 46)
        case .sentence: Spec(size: 21, weight: 400, tracking: -0.25, leading: 2, relativeTo: .title3, most: 52)
        case .body: Spec(size: 17, weight: 400, tracking: -0.1, leading: 4, relativeTo: .body, most: 50)
        case .button: Spec(size: 17, weight: 540, tracking: -0.1, leading: 0, relativeTo: .body, most: 42)
        case .caption: Spec(size: 14, weight: 440, tracking: 0, leading: 2, relativeTo: .footnote, most: 42)
        case .small: Spec(size: 12, weight: 460, tracking: 0, leading: 0, relativeTo: .caption2, most: 30)
        }
    }
}

/// Registers the bundled font and builds cuts from its weight axis.
@MainActor
enum FontBook {
    static let name = "HankenGrotesk-Regular"
    private static var fonts: [String: CTFont] = [:]

    /// A missing font falls back to the system's without a word. This says the word.
    static func check() {
        let font = CTFontCreateWithName(name as CFString, 12, nil)
        guard CTFontCopyPostScriptName(font) as String != name else { return }
        Logger(subsystem: "com.bryllim.templates.cirrus", category: "fonts").fault("\(name, privacy: .public) did not load")
        assertionFailure("Missing font \(name)")
    }

    static func font(size: CGFloat, weight: CGFloat) -> Font { Font(coreText(size: size, weight: weight)) }

    static func coreText(size: CGFloat, weight: CGFloat) -> CTFont {
        let key = "\(size)-\(weight)"
        if let font = fonts[key] { return font }
        // An axis tag is four ASCII letters packed into an integer.
        let axis = "wght".utf8.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        let attributes: [CFString: Any] = [kCTFontNameAttribute: name, kCTFontVariationAttribute: [NSNumber(value: axis): weight]]
        let font = CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes(attributes as CFDictionary), size, nil)
        fonts[key] = font
        return font
    }
}

private struct TypeStyleModifier: ViewModifier {
    private let spec: TypeStyle.Spec
    @ScaledMetric private var size: CGFloat

    init(_ style: TypeStyle) {
        spec = style.spec
        _size = ScaledMetric(wrappedValue: style.spec.size, relativeTo: style.spec.relativeTo)
    }

    func body(content: Content) -> some View {
        let shown = min(size, spec.most)
        content.font(FontBook.font(size: shown, weight: spec.weight)).tracking(spec.tracking * shown / spec.size).lineSpacing(spec.leading)
    }
}

extension View {
    func typeStyle(_ style: TypeStyle) -> some View { modifier(TypeStyleModifier(style)) }
}
