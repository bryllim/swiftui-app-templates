import SwiftUI

/// The end of a session. The faces earned in it are cut into the stone one after another, and then the numbers are given.
struct StudyFinish: View {
    var summary: StudySummary
    var stone: StoneChoice
    var done: () -> Void

    /// How many of the new faces have been cut so far.
    @State private var cut = 0
    @State private var nudge = StoneView.Nudge()
    @State private var isTold = false
    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.self) private var environment

    /// One cut for each word, up to as many as anyone would sit through.
    private var cuts: Int { min(summary.gained, 9) }
    private var share: Double { cuts == 0 ? summary.share : summary.before + (summary.share - summary.before) * Double(cut) / Double(cuts) }
    private var mood: Mood { summary.share >= 1 && cut == cuts ? .brilliant : .studying }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: Metrics.wide + Metrics.large)
                    StoneView(look: StoneLook(choice: stone, share: share, mood: mood), diameter: min(300, proxy.size.width * 0.74),
                              entrance: [-0.2, 1.1, 0], nudge: nudge)
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: Metrics.wide)
                    Headline(headline).contentTransition(.numericText())
                    Text(detail).textStyle(.body).foregroundStyle(palette.textQuiet.color).padding(.top, 8)
                    numbers.padding(.top, 26)
                    Button("Done", action: done).buttonStyle(PrimaryButtonStyle()).padding(.top, 28)
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.bottom, Metrics.medium)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .task { await polish() }
    }

    private var headline: String {
        cuts > 0 ? "\(Wording.plural(isTold ? summary.gained : max(cut, 0), "new facet"))" : "That’s all for now"
    }

    private var detail: String {
        if summary.gained > 0 { return summary.share >= 1 ? "The stone is finished. Every word in it is known." : "One for each word that is now known." }
        if summary.lost > 0 { return "\(Wording.plural(summary.lost, "word")) slipped, and will have to be learned again." }
        return "No new facets today. A word is known after three weeks without a slip."
    }

    private var numbers: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 0) { figures }
            VStack(alignment: .leading, spacing: 14) { figures }
        }
        // It keeps its place from the start, so nothing moves when it arrives.
        .opacity(isTold ? 1 : 0)
        .blur(radius: isTold ? 0 : 10)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var figures: some View {
        figure("\(summary.answered)", "answered")
        figure("\(summary.remembered)", "remembered")
        figure(summary.minutes < 1 ? "<1" : "\(Int(summary.minutes.rounded()))", summary.minutes < 1.5 ? "minute" : "minutes")
    }

    private func figure(_ value: String, _ name: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).textStyle(.title).foregroundStyle(palette.text.color)
            Text(name).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
        }
        .fixedSize()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func polish() async {
        if !reducesMotion {
            try? await Task.sleep(for: .milliseconds(700))
            while cut < cuts, !Task.isCancelled {
                withAnimation(Motion.focus) { cut += 1 }
                nudge = StoneView.Nudge(count: cut, isLit: true)
                haptics?.lit()
                try? await Task.sleep(for: .milliseconds(620))
            }
        }
        withAnimation(environment.motion(Motion.focus)) { (cut, isTold) = (cuts, true) }
    }
}
