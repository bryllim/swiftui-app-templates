import SwiftUI

/// The one large figure on a screen. The symbol and the cents step back so the amount itself is read
/// first, and it shrinks before it would ever wrap.
struct FigureText: View {
    let money: Money
    let format: MoneyFormat
    let width: CGFloat
    var size: CGFloat = 76
    var isOver = false
    /// Grows with the text around it, so it is still the largest thing there; the width has the last word.
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    var body: some View {
        let pieces = format.pieces(money)
        let cut = fitted(pieces)
        text(pieces, cut: cut)
            .lineLimit(1)
            .fixedSize()
            .contentTransition(.numericText(value: Double(money.minor)))
            // Trims the line box to about the height of the figures.
            .padding(.top, -cut.size * 0.16)
            .padding(.bottom, -cut.size * 0.2)
            .accessibilityLabel(format.string(money))
    }

    private static let smallShare: CGFloat = 0.48
    private static let tracking: CGFloat = -0.03

    private func text(_ pieces: [MoneyFormat.Piece], cut: FontCut) -> Text {
        let small = FontCut(size: cut.size * Self.smallShare, weight: cut.weight + 30)
        // Lines the tops of the small pieces up with the tops of the figures.
        let raise = CTFontGetCapHeight(FontBook.coreTextFont(cut)) - CTFontGetCapHeight(FontBook.coreTextFont(small)) - small.size * 0.07
        let tone = isOver ? Palette.over : Palette.ink
        return pieces.reduce(Text(verbatim: "")) { text, piece in
            let isWhole = piece.role == .whole
            let next = Text(verbatim: piece.text)
                .font(FontBook.font(isWhole ? cut : small))
                .tracking((isWhole ? cut.size : small.size) * Self.tracking)
                .baselineOffset(piece.role == .symbol ? raise : 0)
                .foregroundStyle(isWhole ? tone : tone.faded(isOver ? 0.74 : 0.6))
            return Text("\(text)\(next)")
        }
    }

    private func fitted(_ pieces: [MoneyFormat.Piece]) -> FontCut {
        let cut = FontCut(size: size * scale, weight: 420)
        let natural = pieces.reduce(0) { total, piece in
            let size = piece.role == .whole ? cut.size : cut.size * Self.smallShare
            let set = FontCut(size: size, weight: cut.weight)
            return total + FontBook.width(of: piece.text, in: set) + CGFloat(piece.text.count) * size * Self.tracking
        }
        guard natural > width, natural > 0 else { return cut }
        return FontCut(size: (cut.size * width / natural).rounded(.down), weight: cut.weight)
    }
}

#Preview("Figures") {
    let dollars = MoneyFormat(currency: .usd, locale: Locale(identifier: "en_US"))
    let yen = MoneyFormat(currency: Currency("JPY"), locale: Locale(identifier: "ja_JP"))
    return VStack(alignment: .leading, spacing: 40) {
        FigureText(money: Money(38_388), format: dollars, width: 340)
        FigureText(money: Money(12_345_678), format: dollars, width: 340)
        FigureText(money: Money(4_200), format: yen, width: 340)
        FigureText(money: Money(14_210), format: dollars, width: 340, isOver: true)
    }
    .padding(Space.edge)
    .background(Palette.ground)
}
