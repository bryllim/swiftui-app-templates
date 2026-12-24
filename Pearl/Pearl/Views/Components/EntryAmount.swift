import SwiftUI

/// The amount being typed. Each digit is its own piece: a new one rises out of a blur, a deleted one
/// sinks back into it, and the rest slide to make room.
struct EntryAmount: View {
    let entry: AmountEntry
    let format: MoneyFormat
    var size: CGFloat = 76
    var alignment = Alignment.leading
    var isActive = true
    /// Counts key presses that did nothing; each one nudges the amount.
    var refusals = 0
    /// Set where several amounts can be added up.
    var onAdd: (() -> Void)?

    @State private var width: CGFloat = 320
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                figure
                    // Free to be wider than its share for the moment it takes to be fitted, without pushing the page.
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: alignment)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                if let onAdd, entry.typedMoney != .zero {
                    IconButton(.plus, label: "Add another amount", action: onAdd)
                        .foregroundStyle(Palette.inkSoft)
                        .transition(.opacity)
                }
            }
            if entry.isAdding {
                Text(verbatim: sum).typeStyle(.caption).foregroundStyle(Palette.inkSoft).transition(.opacity)
            }
        }
        .motion(.count, value: entry)
        .motion(.count, value: isActive)
        .modifier(Nudge(refusals: refusals))
    }

    private var figure: some View {
        let glyphs = Glyph.all(in: format.typing(entry))
        let size = fitted(glyphs)
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            ForEach(glyphs) { glyph in
                let cut = glyph.cut(size)
                Text(verbatim: glyph.text)
                    .font(FontBook.font(cut))
                    .baselineOffset(glyph.role == .symbol ? raise(cut, under: FontCut(size: size, weight: Glyph.weight)) : 0)
                    .foregroundStyle(tone(glyph))
                    .padding(.trailing, cut.size * Glyph.tracking)
                    .transition(.digit(height: size))
            }
            if isActive {
                Capsule().fill(Palette.ink)
                    .frame(width: 2, height: size * 0.72)
                    .alignmentGuide(.firstTextBaseline) { $0.height }
                    .padding(.leading, size * 0.07)
                    .transition(.opacity)
            }
        }
        .fixedSize()
        // Trims the line box to about the height of the figures.
        .padding(.top, -size * 0.16)
        .padding(.bottom, -size * 0.2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Amount")
        .accessibilityValue(format.string(entry.total))
    }

    /// The amount is already far larger than any text. At the largest text sizes it gives some of its
    /// height back, so what is typed about it stays in view above the keys.
    private var wanted: CGFloat { typeSize.isAccessibilitySize && size > 40 ? 60 : size * scale }

    private func tone(_ glyph: Glyph) -> Tone {
        if entry.isZero && !entry.isAdding && glyph.role == .whole { return Palette.inkFaint }
        return glyph.role == .symbol ? Palette.ink.faded(0.6) : Palette.ink
    }

    /// Lines the top of the small symbol up with the tops of the figures.
    private func raise(_ small: FontCut, under large: FontCut) -> CGFloat {
        CTFontGetCapHeight(FontBook.coreTextFont(large)) - CTFontGetCapHeight(FontBook.coreTextFont(small)) - small.size * 0.07
    }

    private func fitted(_ glyphs: [Glyph]) -> CGFloat {
        let natural = glyphs.reduce(wanted * 0.14) { total, glyph in
            let cut = glyph.cut(wanted)
            return total + FontBook.width(of: glyph.text, in: cut) + cut.size * Glyph.tracking
        }
        return natural > width ? (wanted * width / natural).rounded(.down) : wanted
    }

    private var sum: String {
        let parts = entry.settled + (entry.typedMoney == .zero ? [] : [entry.typedMoney])
        return parts.map { format.string($0) }.joined(separator: " + ") + (entry.typedMoney == .zero ? " +" : "")
    }
}

/// One character of the amount, named so that it keeps its identity while others come and go.
private struct Glyph: Identifiable {
    let id: String
    let text: String
    let role: MoneyFormat.Piece.Role

    static let weight: CGFloat = 420
    static let tracking: CGFloat = -0.03

    func cut(_ size: CGFloat) -> FontCut {
        role == .symbol ? FontCut(size: size * 0.48, weight: Self.weight + 30) : FontCut(size: size, weight: Self.weight)
    }

    static func all(in pieces: [MoneyFormat.Piece]) -> [Glyph] {
        var digits = 0
        var glyphs: [Glyph] = []
        for piece in pieces {
            guard piece.role != .symbol else {
                glyphs.append(Glyph(id: "symbol", text: piece.text, role: .symbol))
                continue
            }
            for (index, character) in piece.text.enumerated() {
                let name: String
                if character.isNumber {
                    // Digits are counted from the left, where typing never disturbs them.
                    name = "digit \(digits) \(character)"
                    digits += 1
                } else {
                    // Separators are counted from the right, so a comma slides along instead of blinking.
                    name = "mark \(piece.text.count - index) \(character)"
                }
                glyphs.append(Glyph(id: name, text: String(character), role: piece.role))
            }
        }
        return glyphs
    }
}

private struct DigitBlur: ViewModifier {
    let isAway: Bool
    let rise: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isMoved = isAway && !reduceMotion
        content
            .opacity(isAway ? 0 : 1)
            .blur(radius: isMoved ? 9 : 0)
            .scaleEffect(isMoved ? 0.82 : 1)
            .offset(y: isMoved ? rise : 0)
    }
}

private extension AnyTransition {
    @MainActor
    static func digit(height: CGFloat) -> AnyTransition {
        .modifier(active: DigitBlur(isAway: true, rise: height * 0.4), identity: DigitBlur(isAway: false, rise: 0))
    }
}

/// One short step aside and back, for a key that had nothing to do.
struct Nudge: ViewModifier {
    let refusals: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        // Captured as a value, because the animator's closure runs off the main actor.
        let distance = reduceMotion ? 0.0 : 1.0
        return content.keyframeAnimator(initialValue: 0.0, trigger: refusals) { view, offset in
            view.offset(x: offset * distance)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(-5, duration: 0.07)
                CubicKeyframe(0, duration: 0.16)
            }
        }
    }
}

#Preview("Typing") {
    @Previewable @State var entry = AmountEntry(currency: .usd, amount: Money(1_250))
    VStack(alignment: .leading, spacing: 34) {
        EntryAmount(entry: entry, format: MoneyFormat(currency: .usd), onAdd: { entry.press(.plus) })
        NumberPad(currency: .usd) { entry.press($0) }
    }
    .padding(Space.edge)
    .foregroundStyle(Palette.ink)
    .background(Palette.sheet)
}
