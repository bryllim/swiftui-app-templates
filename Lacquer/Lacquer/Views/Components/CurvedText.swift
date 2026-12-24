import CoreText
import SwiftUI

/// A line of words along the top of a circle, one letter at a time.
struct CurvedText: View {
    var text: String
    var style: TypeStyle
    /// To the foot of the letters.
    var radius: CGFloat
    var maximumWidth: CGFloat

    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1

    var body: some View {
        let size = style.size * min(scale, 1.5), letters = Self.set(text, style: style, size: size, within: maximumWidth)
        let total = letters.reduce(0) { $0 + $1.width }
        ZStack {
            ForEach(Array(letters.enumerated()), id: \.offset) { index, letter in
                Text(letter.text).font(Typeface.font(style, size: size)).fixedSize()
                    .offset(y: -radius)
                    .rotationEffect(.radians((letter.start + letter.width / 2 - total / 2) / radius))
            }
        }
        .frame(width: 0, height: 0)
        .accessibilityElement()
        .accessibilityLabel(text)
    }

    private struct Letter { var text: String; var start: CGFloat; var width: CGFloat }

    private static func set(_ text: String, style: TypeStyle, size: CGFloat, within limit: CGFloat) -> [Letter] {
        let font = Typeface.ctFont(size: size, weight: style.weight, width: style.width)
        func width(_ text: String) -> CGFloat {
            guard let string = CFAttributedStringCreate(nil, text as CFString, [kCTFontAttributeName: font] as CFDictionary) else { return 0 }
            return CTLineGetTypographicBounds(CTLineCreateWithAttributedString(string), nil, nil, nil)
        }
        var letters: [Letter] = [], used = "", before: CGFloat = 0
        for character in text {
            used.append(character)
            // Measured as part of the word so far, so that kerning is kept.
            let now = width(used)
            if now > limit { letters.append(Letter(text: "…", start: before, width: width("…"))); break }
            letters.append(Letter(text: String(character), start: before, width: now - before))
            before = now
        }
        return letters
    }
}
