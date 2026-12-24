import SwiftUI

/// The card. There is no box round it: only the word, and what it means once light has passed across it.
///
/// `turn` runs from 0, the question, to 1, the answer, and can be stopped anywhere between by a finger. One band of
/// light crosses from left to right as it goes. The word tips away behind the band and rises to make room, and the
/// answer comes into focus from the side the band has already crossed.
struct TurningWord: View, Animatable {
    var card: StudyCard
    var turn: CGFloat
    var width: CGFloat

    @Environment(\.palette) private var palette

    nonisolated var animatableData: CGFloat {
        get { turn }
        set { turn = newValue }
    }

    private var isLatin: Bool { WordSize.isLatin(card.question) }

    var body: some View {
        // A meaning is only the way to the word that is wanted, so it is not set as large as one.
        let size = min(WordSize.question(card.question, width: width), card.mode == .type ? 68 : .infinity), rise = ease(turn), shrink = 1 - rise * (isLatin ? 0.26 : 0.36)
        VStack(spacing: 0) {
            word(size: size)
                .scaleEffect(shrink, anchor: .bottom)
                .rotation3DEffect(.degrees(sin(Double(min(max(turn, 0), 1)) * .pi) * 16), axis: (x: 0.25, y: 1, z: 0), perspective: 0.5)
            // The answer has no height until it is wanted, so the word alone sits in the true middle.
            Meaning(answer: card.answer, example: card.example, exampleMeaning: card.exampleMeaning, note: card.note, width: width)
                .padding(.top, isLatin ? 26 : 12)
                .modifier(Revealed(turn: turn))
                .reservesHeight(rise)
        }
        .frame(width: width)
    }

    private func word(size: CGFloat) -> some View {
        Word(text: card.question, size: size, width: width, fill: palette.text.color)
            // Only the letters catch the light, never the air between them.
            .overlay { Word(text: card.question, size: size, width: width, fill: band).opacity(isPassing ? 1 : 0).accessibilityHidden(true) }
            .background {
                // On black the lit letters also glow a little.
                if palette.isDark, isPassing {
                    Word(text: card.question, size: size, width: width, fill: glow).blur(radius: 16).accessibilityHidden(true)
                }
            }
    }

    private var isPassing: Bool { turn > 0.001 && turn < 0.999 }
    /// Where the middle of the band is, across the word. It starts and ends clear of the letters.
    private var middle: CGFloat { turn * 1.7 - 0.35 }

    private var glow: LinearGradient {
        LinearGradient(stops: stops([(-0.3, .init(0xFFFFFF, alpha: 0)), (0, .init(0xFFFFFF, alpha: 0.75)), (0.3, .init(0xFFFFFF, alpha: 0))]),
                       startPoint: .leading, endPoint: .trailing)
    }

    /// The light itself: the letters under it go to white on black, and to bare metal on white, with the shade that
    /// comes ahead of a hard light.
    private var band: LinearGradient {
        let bright = palette.isDark ? Pigment(0xFFFFFF) : Pigment(0xC4C4CE), shade = palette.isDark ? Pigment(0x3A3A40) : Pigment(0x0B0B0D)
        return LinearGradient(stops: stops([(-0.40, bright.opacity(0)), (-0.05, bright), (0.03, bright), (0.14, shade.opacity(0.85)), (0.40, shade.opacity(0))]),
                              startPoint: UnitPoint(x: 0, y: 0.3), endPoint: UnitPoint(x: 1, y: 0.7))
    }

    private func stops(_ marks: [(CGFloat, Pigment)]) -> [Gradient.Stop] {
        marks.map { Gradient.Stop(color: $0.1.color, location: min(max(middle + $0.0, 0), 1)) }
    }

    private func ease(_ t: CGFloat) -> CGFloat {
        let t = min(max(t, 0), 1)
        return t * t * (3 - 2 * t)
    }
}

/// The answer side: what it means, then the word in use.
private struct Meaning: View {
    var answer: String
    var example: String?
    var exampleMeaning: String?
    var note: String?
    var width: CGFloat

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            Word(text: answer, size: WordSize.answer(answer, width: width), width: width, fill: palette.text.color)
            if let example {
                VStack(spacing: 5) {
                    Text(example).textStyle(.heading).foregroundStyle(palette.text.color)
                    if let exampleMeaning { Text(exampleMeaning).textStyle(.body).foregroundStyle(palette.textQuiet.color) }
                }
                .padding(.top, 30)
            }
            if let note {
                Text(note).textStyle(.body).foregroundStyle(palette.textQuiet.color).padding(.top, example == nil ? 22 : 14)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: min(width, 320))
    }
}

/// Comes into focus behind the band.
private struct Revealed: ViewModifier {
    var turn: CGFloat

    func body(content: Content) -> some View {
        let seen = min(max((turn - 0.3) / 0.7, 0), 1), edge = turn * 1.7 - 0.35
        content
            .blur(radius: (1 - seen) * 16)
            .opacity(Double(seen))
            .mask {
                LinearGradient(stops: [.init(color: .black, location: min(max(edge - 0.35, 0), 1)),
                                       .init(color: turn > 0.999 ? .black : .clear, location: min(max(edge, 0.001), 1))],
                               startPoint: .leading, endPoint: .trailing)
                    .padding(-40)
            }
    }
}

/// Gives a view only part of its height in the layout, while still drawing all of it from the top.
private struct PartialHeight: Layout {
    var share: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(proposal) ?? .zero
        return CGSize(width: size.width, height: size.height * share)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top, proposal: ProposedViewSize(width: proposal.width, height: nil))
    }
}

private extension View {
    func reservesHeight(_ share: CGFloat) -> some View { PartialHeight(share: share) { self } }
}
