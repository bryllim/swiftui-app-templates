import CoreText
import SwiftUI

/// Text that, when it has to be cut short, is cut between words. SwiftUI cuts between letters.
struct WholeWords: View {
    let text: String
    let style: TypeStyle
    let lines: Int
    let width: CGFloat
    @ScaledMetric private var scaled: CGFloat

    init(_ text: String, _ style: TypeStyle, lines: Int, width: CGFloat) {
        self.text = text
        self.style = style
        self.lines = lines
        self.width = width
        _scaled = ScaledMetric(wrappedValue: style.spec.size, relativeTo: style.spec.relativeTo)
    }

    var body: some View {
        let size = min(scaled, style.spec.ceiling)
        Text(WordCut.cut(text, to: lines, width: width, style: style, size: size))
            .typeset(style)
            .lineLimit(lines)
            .accessibilityLabel(text)
    }
}

@MainActor
enum WordCut {
    private struct Key: Hashable {
        let text: String, lines: Int, width: CGFloat, style: TypeStyle, size: CGFloat
    }

    private static var done: [Key: String] = [:]

    static func cut(_ text: String, to lines: Int, width: CGFloat, style: TypeStyle, size: CGFloat) -> String {
        guard width > 0, lines > 0 else { return text }
        let key = Key(text: text, lines: lines, width: width, style: style, size: size)
        if let known = done[key] { return known }
        if done.count > 400 { done.removeAll() }
        let result = measure(text.replacingOccurrences(of: "\n", with: " "), lines, width, style.spec, size)
        done[key] = result
        return result
    }

    private static func measure(_ text: String, _ lines: Int, _ width: CGFloat, _ spec: TypeStyle.Spec, _ size: CGFloat) -> String {
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: spec.face.font(size: size), kCTKernAttributeName: spec.tracking * size / spec.size
        ]
        func typesetter(_ words: String) -> CTTypesetter? {
            CFAttributedStringCreate(nil, words as CFString, attributes as CFDictionary).map(CTTypesetterCreateWithAttributedString)
        }
        guard let whole = typesetter(text) else { return text }
        let length = (text as NSString).length
        var start = 0
        for _ in 1..<max(2, lines) where lines > 1 { start += CTTypesetterSuggestLineBreak(whole, start, width) }
        if start + CTTypesetterSuggestLineBreak(whole, start, width) >= length { return text }

        // The last line has to hold the ellipsis as well, so words are taken off it until it does.
        var end = start + CTTypesetterSuggestLineBreak(whole, start, width)
        let original = text as NSString
        while end > start {
            let line = Excerpt.closed(original.substring(with: NSRange(location: start, length: end - start)))
            if let set = typesetter(line), CTTypesetterSuggestLineBreak(set, 0, width * 0.985) >= (line as NSString).length {
                return original.substring(to: start) + line
            }
            let shorter = original.rangeOfCharacter(from: .whitespaces, options: .backwards, range: NSRange(location: start, length: end - start - 1))
            guard shorter.location != NSNotFound else { break }
            end = shorter.location
        }
        return text
    }
}
