import CoreText
import SwiftUI

/// A word or two in Gloock, as outlines.
///
/// `Text` trims anything that hangs outside a letter's own width, and in this face nearly every serif does. Drawing
/// the outlines keeps them whole, lets a word be centred by what can be seen of it, and gives light a shape to fall on.
struct Lettering: Shape {
    let size: CGSize
    private let outline: Path

    func path(in rect: CGRect) -> Path {
        outline.offsetBy(dx: rect.midX - size.width / 2, dy: rect.midY - size.height / 2)
    }

    /// - Parameter width: no line is longer than this. Lines are broken between words and kept about equally long.
    static func make(_ text: String, size: CGFloat, width: CGFloat) -> Lettering {
        let key = "\(text)|\(size)|\(width)" as NSString
        if let kept = kept.object(forKey: key) { return kept.lettering }
        let made = Lettering(text, size: size, width: width)
        kept.setObject(Entry(made), forKey: key)
        return made
    }

    private init(_ text: String, size: CGFloat, width: CGFloat) {
        // Kana already sit in squares with air built in; tightening them only makes them collide.
        let isLatin = WordSize.isLatin(text)
        let attributes: [NSAttributedString.Key: Any] = [
            .init(kCTFontAttributeName as String): Typeface.gloock.font(size: size),
            .init(kCTKernAttributeName as String): isLatin ? size * -0.02 : 0
        ]
        let typesetter = CTTypesetterCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        let length = (text as NSString).length
        func breaks(_ width: CGFloat) -> [CFRange] {
            var ranges: [CFRange] = [], start = 0
            while start < length {
                let count = max(1, CTTypesetterSuggestLineBreak(typesetter, start, Double(width)))
                ranges.append(CFRange(location: start, length: count))
                start += count
            }
            return ranges
        }
        // The narrowest setting with no more lines than the widest has the most even ones.
        var ranges = breaks(width), narrower = width
        while ranges.count > 1, narrower > width * 0.5 {
            narrower -= width * 0.03
            let tried = breaks(narrower)
            guard tried.count == ranges.count else { break }
            ranges = tried
        }
        let leading = size * (size > 60 ? 0.94 : 1.12)
        var whole = Path(), widest: CGFloat = 0
        for (index, range) in ranges.enumerated() {
            let line = Self.outline(of: CTTypesetterCreateLine(typesetter, range)), ink = line.boundingRect
            widest = max(widest, ink.width)
            whole.addPath(line.offsetBy(dx: -ink.midX, dy: size * 0.78 + CGFloat(index) * leading))
        }
        self.size = CGSize(width: widest, height: size + CGFloat(ranges.count - 1) * leading)
        outline = whole.offsetBy(dx: widest / 2, dy: 0)
    }

    private static func outline(of line: CTLine) -> Path {
        var path = Path()
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let count = CTRunGetGlyphCount(run), all = CFRange(location: 0, length: 0)
            var glyphs = [CGGlyph](repeating: 0, count: count), places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, all, &glyphs)
            CTRunGetPositions(run, all, &places)
            // A run set in a fallback face carries that face, not the one asked for.
            guard let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String].map({ unsafeDowncast($0 as AnyObject, to: CTFont.self) }) else { continue }
            for (glyph, place) in zip(glyphs, places) {
                guard let letter = CTFontCreatePathForGlyph(font, glyph, nil) else { continue }
                path.addPath(Path(letter), transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: place.x, ty: -place.y))
            }
        }
        return path
    }

    private final class Entry {
        let lettering: Lettering
        init(_ lettering: Lettering) { self.lettering = lettering }
    }

    /// Outlining a word takes a fraction of a millisecond, but a turning word asks for it every frame.
    nonisolated(unsafe) private static let kept = NSCache<NSString, Entry>()
}

/// How large a word can be set, judged by the letters in it.
enum WordSize {
    /// The word on its own, as large as the width allows.
    static func question(_ text: String, width: CGFloat) -> CGFloat {
        guard isLatin(text) else { return text.count == 1 ? 216 : min(130, width / CGFloat(text.count) * 0.96) }
        // The longest word decides, because a word is never broken.
        let longest = text.split(separator: " ").map { ems(String($0)) }.max() ?? 1
        return min(118, max(34, width / longest))
    }

    static func answer(_ text: String, width: CGFloat) -> CGFloat {
        let longest = text.split(separator: " ").map { ems(String($0)) }.max() ?? 1
        // One line if it can be, then smaller type over more of them.
        let ideal = width / max(1, ems(text)) * (text.count > 60 ? 3.1 : text.count > 22 ? 2.1 : 1)
        return min(text.count > 22 ? 34 : 44, max(27, ideal), width / longest)
    }

    static func isLatin(_ text: String) -> Bool { !text.unicodeScalars.contains { $0.value > 0x2E80 } }

    /// Width of the text in ems, tracking included.
    private static func ems(_ text: String) -> CGFloat {
        let attributes = [NSAttributedString.Key(kCTFontAttributeName as String): Typeface.gloock.font(size: 100)]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        return max(0.3, CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) / 100 - CGFloat(text.count) * 0.02 + 0.06)
    }
}

/// Outlined lettering in a layout, growing with Dynamic Type as far as the width allows.
struct Word<Fill: ShapeStyle>: View {
    var text: String
    var size: CGFloat
    var width: CGFloat
    var fill: Fill

    @ScaledMetric(relativeTo: .title) private var unit: CGFloat = 1

    var body: some View {
        let longest = text.split(separator: " ").map { WordSize.question(String($0), width: width) }.min() ?? size
        // Words already set to fill the width stay as they are; the small ones grow.
        let lettering = Lettering.make(text, size: max(size, min(size * unit, longest, 72)), width: width)
        lettering.fill(fill)
            .frame(width: lettering.size.width, height: lettering.size.height)
            .accessibilityElement()
            .accessibilityLabel(text)
    }
}
