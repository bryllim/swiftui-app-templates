import SwiftUI

/// How much is remembered, what it took, and what is coming.
struct ProgressScreen: View {
    let model: ProgressViewModel
    /// The day the curve is held at, for pictures.
    var held: Int?

    @Environment(\.self) private var environment
    @Environment(Router.self) private var router

    var body: some View {
        ZStack {
            switch model.state {
            case .loading: ProgressSkeleton().transition(.focus)
            case .empty:
                StateMessage(stone: .mascot(.waiting), title: "Nothing to show yet", message: "Answer a few cards, and what you remember will be drawn here.",
                             actionTitle: "Go to Review") { router.tab = .home }
                    .transition(.focus)
            case .loaded(let summary): ProgressPage(summary: summary, day: held).transition(.focus)
            case .failed(let failure): FailureMessage(failure: failure) { await model.retry() }.transition(.focus)
            }
        }
        .animation(environment.motion(Motion.focus), value: model.state.kind)
        .observing(model)
    }
}

private struct ProgressPage: View {
    var summary: ProgressSummary
    @State var day: Int?
    @State private var worked: Int?
    @State private var coming: Int?

    @Environment(\.palette) private var palette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                remembered
                section("Time spent", reading: worked.map(summary.minutes) ?? summary.usualMinutes) {
                    CutBars(values: summary.minutes, lit: worked ?? summary.minutes.count - 1, labels: letters(from: -(summary.minutes.count - 1), summary.minutes.count), height: 54)
                        .modifier(Scrubbed(name: "Time spent on each of the last two weeks’ days", count: summary.minutes.count, rest: summary.minutes.count - 1,
                                           isLine: false, index: $worked) { summary.minutes(at: $0) })
                }
                section("Coming up", reading: coming.map(summary.ahead) ?? summary.ahead(at: 0)) {
                    CutBars(values: summary.ahead.map(Double.init), lit: coming ?? 0, labels: letters(from: 0, summary.ahead.count), height: 54)
                        .modifier(Scrubbed(name: "Cards due on each of the next two weeks’ days", count: summary.ahead.count, rest: 0,
                                           isLine: false, index: $coming) { summary.ahead(at: $0) })
                }
            }
            .padding(.top, Metrics.medium)
            .padding(.horizontal, Metrics.margin)
            .padding(.bottom, Metrics.wide + Metrics.medium)
        }
        .scrollIndicators(.hidden)
        .fadesUnderCrown()
    }

    private var remembered: some View {
        let index = day ?? summary.curveToday, reading = summary.curve(at: index)
        return VStack(alignment: .leading, spacing: 0) {
            Headline(reading.value).contentTransition(.numericText())
            Text(reading.day).textStyle(.body).foregroundStyle(palette.textQuiet.color).padding(.top, 6)
            MemoryRidge(curve: summary.curve, index: index)
                .frame(height: 230)
                // It runs off both sides, as time does.
                .padding(.horizontal, -Metrics.margin)
                .modifier(Scrubbed(name: "Words remembered", count: summary.curve.words.count, rest: summary.curveToday, isLine: true, index: $day) { index in
                    let reading = summary.curve(at: index)
                    return "\(reading.day), \(reading.value)"
                })
                .padding(.top, Metrics.large)
            Text(summary.note).textStyle(.body).foregroundStyle(palette.textQuiet.color).padding(.top, 18)
        }
        .animation(Motion.tap, value: day)
    }

    private func section(_ title: String, reading: String, @ViewBuilder chart: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).textStyle(.heading).foregroundStyle(palette.text.color).accessibilityAddTraits(.isHeader)
            Text(reading).textStyle(.body).foregroundStyle(palette.textQuiet.color).padding(.top, 2)
                .accessibilityHidden(true)
            chart().padding(.top, 20)
        }
        .padding(.top, 46)
    }

    /// The first letter of each day of the week.
    private func letters(from first: Int, _ count: Int) -> [String] {
        (0..<count).map { Wording.weekday(summary.today + first + $0, .short) }
    }
}

private struct ProgressSkeleton: View {
    var body: some View {
        Skeleton(label: "Loading your progress") {
            VStack(alignment: .leading, spacing: 0) {
                SkeletonText("103 words", .headline)
                SkeletonText("Remembered today", .body).padding(.top, 6)
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(0..<13, id: \.self) { index in SkeletonBar(width: nil, height: 96 + CGFloat(index < 7 ? index * 18 : (13 - index) * 17)) }
                }
                .frame(height: 230, alignment: .bottom)
                .padding(.horizontal, -Metrics.margin)
                .padding(.top, Metrics.large)
                SkeletonText("97 of 186 words are known for good.", .body).padding(.top, 18)
                SkeletonText("Time spent", .heading).padding(.top, 46)
                SkeletonText("About 5 minutes on a usual day", .body).padding(.top, 2)
                HStack(alignment: .bottom, spacing: 4) { ForEach(0..<14, id: \.self) { _ in SkeletonBar(width: nil, height: 34) } }.padding(.top, 40)
            }
            .padding(.top, Metrics.medium)
            .padding(.horizontal, Metrics.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

#if DEBUG
#Preview("Loaded") { PreviewStage(.loaded) { ProgressScreen(model: $0.progress) } }
#Preview("Loaded, light") { PreviewStage(.loaded, scheme: .light) { ProgressScreen(model: $0.progress) } }
#Preview("Held on a day") { PreviewStage(.loaded) { ProgressScreen(model: $0.progress, held: 50) } }
#Preview("Empty") { PreviewStage(.empty) { ProgressScreen(model: $0.progress) } }
#Preview("Empty, light") { PreviewStage(.empty, scheme: .light) { ProgressScreen(model: $0.progress) } }
#Preview("Loading") { PreviewStage(.loading) { ProgressScreen(model: $0.progress) } }
#Preview("Loading, light") { PreviewStage(.loading, scheme: .light) { ProgressScreen(model: $0.progress) } }
#Preview("Error") { PreviewStage(.error) { ProgressScreen(model: $0.progress) } }
#Preview("Error, light") { PreviewStage(.error, scheme: .light) { ProgressScreen(model: $0.progress) } }
#endif
