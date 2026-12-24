import SwiftUI

/// The meanings to choose from, one under another.
struct OptionList: View {
    var options: [String]
    var choose: (String) -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                RowButton { choose(option) } label: {
                    Text(option).textStyle(.body).foregroundStyle(palette.text.color)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        .contentShape(.rect)
                }
                .overlay(alignment: .top) { Rectangle().fill(palette.hairline.color).frame(height: 1) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Meanings to choose from")
    }
}

/// A line to write the answer on.
struct AnswerField: View {
    var check: (String) -> Void
    var startsWith = ""

    @Environment(\.palette) private var palette
    @FocusState private var isFocused: Bool
    @State private var text = ""
    @ScaledMetric(relativeTo: .title) private var size: CGFloat = 28

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        VStack(spacing: Metrics.medium) {
            TextField("Your answer", text: $text, prompt: Text("Write it here").foregroundStyle(palette.textQuiet.color))
                .textFieldStyle(.plain)
                .font(Font(Typeface.gloock.font(size: min(size, 46))))
                .multilineTextAlignment(.center)
                .foregroundStyle(palette.text.color)
                .tint(palette.text.color)
                .plainKeyboard()
                .submitLabel(.done)
                .focused($isFocused)
                .onSubmit { if !isEmpty { check(text) } }
                .accessibilityLabel("Your answer")
                .frame(minHeight: Metrics.target)
                .overlay(alignment: .bottom) { Rectangle().fill(palette.outline.color).frame(height: 1) }
            // Not knowing is an answer too, and should not have to be typed.
            Button(isEmpty ? "I don’t know" : "Check") { check(text) }.buttonStyle(PrimaryButtonStyle())
        }
        .onAppear {
            text = startsWith
            isFocused = true
        }
    }
}

/// What became of the answer: a word or two, and the letters that were missed.
struct VerdictLine: View {
    var verdict: StudyVerdict

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 4) {
            Text(verdict.line).textStyle(.bodyStrong).foregroundStyle(palette.text.color)
            if verdict.suggestion != .good || !verdict.letters.isEmpty, !verdict.given.isEmpty {
                Text("You \(verdict.letters.isEmpty ? "chose" : "wrote") “\(verdict.given)”").textStyle(.caption).foregroundStyle(palette.textQuiet.color)
            }
            if !verdict.letters.isEmpty, !verdict.given.isEmpty { marked.textStyle(.heading) }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    /// Letters that were written are quiet. The ones that were not are at full strength and underlined, so that the
    /// difference does not rest on brightness alone.
    private var marked: Text {
        verdict.letters.reduce(Text(verbatim: "")) { line, letter in
            let next = Text(String(letter.character)).foregroundStyle((letter.isRight ? palette.textQuiet : palette.text).color).underline(!letter.isRight)
            return Text("\(line)\(next)")
        }
    }

    private var spoken: String {
        guard !verdict.given.isEmpty, verdict.suggestion != .good || !verdict.letters.isEmpty else { return verdict.line }
        return "\(verdict.line). You \(verdict.letters.isEmpty ? "chose" : "wrote") \(verdict.given)."
    }
}

/// A word that is heard and not shown: a row of cut stones that moves while it is being said.
struct SpokenWord: View {
    var isSpeaking: Bool
    var play: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    private static let shape: [Double] = [0.22, 0.46, 0.34, 0.78, 1, 0.62, 0.84, 0.4, 0.52, 0.24]

    var body: some View {
        Button(action: play) {
            VStack(spacing: 26) {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !isSpeaking || reducesMotion)) { timeline in
                    Canvas { context, size in
                        let time = timeline.date.timeIntervalSinceReferenceDate, width: CGFloat = 13, gap: CGFloat = 7
                        let left = (size.width - CGFloat(Self.shape.count) * (width + gap) + gap) / 2
                        for (index, share) in Self.shape.enumerated() {
                            // Two waves of different lengths, which never quite line up, like a voice.
                            let sway = isSpeaking && !reducesMotion ? 0.62 + 0.38 * sin(time * 9 + Double(index) * 1.7) * cos(time * 5.3 + Double(index) * 0.8) : 1
                            let height = max(size.height * share * sway, width)
                            CutBar(box: CGRect(x: left + CGFloat(index) * (width + gap), y: (size.height - height) / 2, width: width, height: height),
                                   light: isSpeaking ? 1 : 0.35, palette: palette).draw(in: &context)
                        }
                    }
                }
                .frame(width: 220, height: 112)
                Text(isSpeaking ? "Listen" : "Tap to hear it again").textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                    .contentTransition(.opacity)
            }
            .padding(24)
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hear the word again")
        .accessibilityAddTraits([.isButton, .startsMediaSession])
    }
}
