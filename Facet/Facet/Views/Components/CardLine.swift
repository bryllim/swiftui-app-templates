import SwiftUI

/// A card in a list: the word, what it means, when it comes back, and how firmly it is held as a line underneath.
struct CardLine: View {
    var row: CardRow

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title) private var size: CGFloat = 23

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if typeSize.isAccessibilitySize {
                word
                when
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.medium) {
                    word
                    Spacer(minLength: 0)
                    when.layoutPriority(1)
                }
            }
            Text(row.back).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 13)
        .padding(.bottom, 14)
        .overlay(alignment: .bottom) { StrengthLine(strength: row.strength) }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.front), \(row.back)")
        .accessibilityValue("\(row.detail). \(spokenStrength)")
    }

    private var word: some View {
        Text(row.front)
            .font(Font(Typeface.gloock.font(size: min(size, 44))))
            .foregroundStyle(palette.text.color)
            // The serifs hang outside their letters, and `Text` trims what is outside it.
            .padding(.horizontal, 2).padding(.leading, -2)
    }

    private var when: some View {
        Text(row.detail).textStyle(.caption).foregroundStyle(palette.textQuiet.color).fixedSize()
    }

    private var spokenStrength: String {
        row.strength == 0 ? "" : row.strength >= 1 ? "Known" : "\(Int((row.strength * 100).rounded())) per cent of the way to known"
    }
}

/// A hairline that is lit for as much of its length as the word is held. All of it is lit once the word is known.
struct StrengthLine: View {
    var strength: Double

    @Environment(\.palette) private var palette

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Rectangle().fill(palette.hairline.color)
                Rectangle().fill(LinearGradient(colors: [palette.text.opacity(0.35).color, palette.text.color], startPoint: .leading, endPoint: .trailing))
                    .frame(width: proxy.size.width * strength)
            }
        }
        .frame(height: 1.5)
        .accessibilityHidden(true)
    }
}
