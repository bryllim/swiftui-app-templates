import CoreText
import SwiftUI

/// Literata for anything a person wrote or might say. Figtree, small, for the interface.
enum TypeStyle: CaseIterable {
    /// A month standing on its own.
    case display
    /// The first words of today, and what an empty screen says.
    case headline
    /// A question on a blank sheet.
    case question
    /// The page being written or read.
    case page
    /// The first words of any other day.
    case line
    /// Smaller words in italic: a question above the page, an aside.
    case aside
    /// Text around an entry that explains rather than names.
    case body
    /// Buttons, links and names of things.
    case label
    /// Dates and counts.
    case caption

    struct Spec {
        var face: Typeface
        var size: CGFloat
        var relativeTo: Font.TextStyle
        var tracking: CGFloat = 0
        /// Extra leading as a fraction of size.
        var leading: CGFloat = 0
        /// Large type stops growing here. Past this it only breaks words.
        var ceiling: CGFloat = 80
    }

    var spec: Spec {
        switch self {
        case .display: Spec(face: .literata(weight: 250), size: 54, relativeTo: .largeTitle, tracking: -1.7, ceiling: 74)
        case .headline: Spec(face: .literata(weight: 290), size: 32, relativeTo: .title, tracking: -0.72, leading: 0, ceiling: 50)
        case .question: Spec(face: .literataItalic(weight: 280), size: 32, relativeTo: .title, tracking: -0.6, leading: 0, ceiling: 50)
        case .page: Spec(face: .literata(weight: 320), size: 27, relativeTo: .title2, tracking: -0.40, leading: 0.14, ceiling: 48)
        case .line: Spec(face: .literata(weight: 330), size: 21, relativeTo: .title3, tracking: -0.24, leading: 0.04, ceiling: 42)
        case .aside: Spec(face: .literataItalic(weight: 310), size: 20, relativeTo: .title3, tracking: -0.15, leading: 0.04, ceiling: 42)
        case .body: Spec(face: .figtree(weight: 400), size: 16, relativeTo: .body, leading: 0.30)
        case .label: Spec(face: .figtree(weight: 500), size: 16, relativeTo: .body, ceiling: 38)
        case .caption: Spec(face: .figtree(weight: 450), size: 13.5, relativeTo: .footnote, tracking: 0.02, leading: 0.16)
        }
    }
}

enum Typeface: Hashable {
    case literata(weight: Double)
    case literataItalic(weight: Double)
    case figtree(weight: Double)

    /// The faces the bundle must supply. Checked at launch in debug builds and by the tests.
    static let postScriptNames = ["Literata-Regular", "Literata-Italic", "Figtree-Regular"]

    private var postScriptName: String {
        switch self {
        case .literata: "Literata-Regular"
        case .literataItalic: "Literata-Italic"
        case .figtree: "Figtree-Regular"
        }
    }

    private var weight: Double {
        switch self {
        case .literata(let weight), .literataItalic(let weight), .figtree(let weight): weight
        }
    }

    /// CoreText quietly hands back another font when a name is unknown, so the name is checked on
    /// the font that came back rather than on the request.
    static func missing() -> [String] {
        postScriptNames.filter { name in
            CTFontCopyPostScriptName(CTFontCreateWithName(name as CFString, 12, nil)) as String != name
        }
    }

    /// Literata has an optical size axis. Anything set larger than a paragraph is given the display cut, which
    /// is finer and tighter than the size alone would call for.
    func font(size: CGFloat, bolder: Bool = false) -> CTFont {
        var axes = [Axis.weight: min(900, weight + (bolder ? 180 : 0))]
        if case .figtree = self {} else { axes[Axis.opticalSize] = min(72, max(7, Double(size) * 2.2)) }
        let attributes: [CFString: Any] = [kCTFontNameAttribute: postScriptName, kCTFontVariationAttribute: axes]
        return CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes(attributes as CFDictionary), size, nil)
    }

    /// Four-character axis tags, as the integers CoreText wants.
    private enum Axis {
        static let opticalSize = 0x6F70_737A  // "opsz"
        static let weight = 0x7767_6874  // "wght"
    }
}

private struct Typeset: ViewModifier {
    private let spec: TypeStyle.Spec
    @ScaledMetric private var scaled: CGFloat
    @Environment(\.legibilityWeight) private var legibilityWeight

    init(_ style: TypeStyle) {
        spec = style.spec
        _scaled = ScaledMetric(wrappedValue: style.spec.size, relativeTo: style.spec.relativeTo)
    }

    func body(content: Content) -> some View {
        let size = min(scaled, spec.ceiling)
        content
            .font(Font(spec.face.font(size: size, bolder: legibilityWeight == .bold)))
            .tracking(spec.tracking * size / spec.size)
            .lineSpacing(spec.leading * size)
    }
}

extension View {
    func typeset(_ style: TypeStyle) -> some View { modifier(Typeset(style)) }
}

#Preview("Type styles") {
    VStack(alignment: .leading, spacing: 18) {
        ForEach(TypeStyle.allCases, id: \.self) { Text("Quince, café, 24 Straße").typeset($0) }
    }
    .padding()
}
