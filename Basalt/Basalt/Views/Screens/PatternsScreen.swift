import SwiftUI

/// When in the day focus comes, read off the sand.
struct PatternsScreen: View {
    var model: PatternsViewModel
    var router: Router
    var pebble: Pebble
    var onStart: () -> Void

    var body: some View {
        SandPage(router: router, pebble: pebble) {
            LoadingStage(isLoading: isLoading) {
                PatternsPage(content: .outline, hour: nil) { _ in } onStep: { _ in }
            } content: {
                switch model.state {
                case .loading: Color.clear
                case .empty:
                    StateMessage(title: "No pattern yet", message: "After a session or two, the hours you focus best show up here.",
                                 actionTitle: "Start a session", action: onStart)
                case .failed(let failure):
                    StateMessage(failure: failure, retry: model.retry) { router.sheet = .startOver }
                case .loaded(let content):
                    PatternsPage(content: content, hour: model.hour) { model.hour = $0 } onStep: { model.step($0) }
                }
            }
        }
        .task { await model.observe() }
        .onDisappear { model.hour = nil }
    }

    private var isLoading: Bool { if case .loading = model.state { true } else { false } }
}

private struct PatternsPage: View {
    var content: PatternsContent
    var hour: Int?
    var onScrub: (Int?) -> Void
    var onStep: (Int) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics
    @Environment(\.dynamicTypeSize) private var typeSize

    private var best: Int { content.hours.best ?? 9 }
    private var peak: Int { content.hours.peak ?? best }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    reading.padding(.horizontal, Metrics.margin).padding(.top, 6).padding(.bottom, Metrics.medium)
                    PatternField(hours: content.hours, hour: hour ?? peak, height: fieldHeight(proxy.size.height)) { next in
                        guard next != hour else { return }
                        if next != nil { haptics?.ring(isFifth: next == peak) }
                        onScrub(next)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Focus by hour")
                    .accessibilityValue("\(Wording.hour(hour ?? peak)), \(average(hour ?? peak, spoken: true))")
                    .accessibilityAdjustableAction { onStep($0 == .increment ? 1 : -1) }
                    facts.padding(.horizontal, Metrics.margin).padding(.top, Metrics.large)
                }
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .fadingEdges(top: 0, bottom: 20)
        }
    }

    /// The sand takes what the words leave.
    private func fieldHeight(_ available: CGFloat) -> CGFloat {
        typeSize.isAccessibilitySize ? 200 : min(max(available - 330, 170), 236)
    }

    private var reading: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(hour.map { Wording.hour($0) } ?? Wording.hours(from: best, count: 2)).textStyle(.display).foregroundStyle(palette.text.color)
                .accessibilityAddTraits(.isHeader)
            Text(hour.map { average($0, spoken: false) } ?? "is when you focus most").textStyle(.body).foregroundStyle(palette.textQuiet.color)
        }
        .contentTransition(.opacity)
        .animation(environment.motion(Motion.tap), value: hour)
        .layOnSand(palette)
        .accessibilityElement(children: .combine)
    }

    private func average(_ hour: Int, spoken: Bool) -> String {
        let minutes = Int(content.hours.average(hour).rounded())
        if minutes == 0 { return content.hours.minutes[hour] > 0 ? "less than a minute on an average day" : "nothing in the last four weeks" }
        return "\(spoken ? Wording.spokenDuration(minutes) : Wording.duration(minutes)) on an average day"
    }

    private var facts: some View {
        VStack(spacing: 0) {
            ForEach(rows, id: \.0) { name, value in
                SandLine()
                PairRow(title: name, value: value).padding(.vertical, 13)
            }
        }
    }

    private var rows: [(String, String)] {
        [("Best day", "\(Wording.weekday(content.bestWeekday)), \(Wording.duration(content.bestWeekdayMinutes))"),
         ("Full sessions", "\(content.fullSessions) of \(content.sessions)"),
         ("Days in a row", "\(content.streak)")]
    }
}

private extension PatternsContent {
    /// One low hill with words of the usual length, for while it loads.
    static let outline = PatternsContent(hours: HourPattern(minutes: (0..<24).map { exp(-pow((Double($0) - 11) / 4, 2)) }, days: 28), bestWeekday: 2,
                                         bestWeekdayMinutes: 130, sessions: 100, fullSessions: 90, streak: 6)
}

#if DEBUG
#Preview("Patterns, dark") { PreviewStage(.loaded, arguments: ["-screen", "patterns"]) { RootView(app: $0) } }
#Preview("Patterns, light") { PreviewStage(.loaded, scheme: .light, arguments: ["-screen", "patterns"]) { RootView(app: $0) } }
#Preview("Patterns, loading, dark") { PreviewStage(.loading, arguments: ["-screen", "patterns"]) { RootView(app: $0) } }
#Preview("Patterns, loading, light") { PreviewStage(.loading, scheme: .light, arguments: ["-screen", "patterns"]) { RootView(app: $0) } }
#Preview("Patterns, empty, dark") { PreviewStage(.empty, arguments: ["-screen", "patterns"]) { RootView(app: $0) } }
#Preview("Patterns, empty, light") { PreviewStage(.empty, scheme: .light, arguments: ["-screen", "patterns"]) { RootView(app: $0) } }
#Preview("Patterns, error, dark") { PreviewStage(.error, arguments: ["-screen", "patterns"]) { RootView(app: $0) } }
#Preview("Patterns, error, light") { PreviewStage(.error, scheme: .light, arguments: ["-screen", "patterns"]) { RootView(app: $0) } }
#endif
