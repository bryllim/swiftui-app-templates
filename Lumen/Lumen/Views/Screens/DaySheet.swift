import SwiftUI

/// One day from the year. Tapping a habit puts the record right.
struct DaySheet: View {
    @State var model: DayViewModel
    /// The names it will probably show, so the sheet opens at about the height it will keep.
    var expected: [String] = []
    var onDismissed: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment

    var body: some View {
        BottomSheet(title: model.state.value?.title ?? Wording.weekday(model.day),
                    subtitle: subtitle, subtitleToCome: model.state.isLoading ? ". 4 of 5 done." : "", onDismissed: onDismissed) {
            LoadingStage(isLoading: model.state.isLoading) {
                DaySkeleton(names: expected.isEmpty ? SkeletonBar.samples : expected)
            } content: {
                switch model.state {
                case .loading:
                    EmptyView()
                case .empty:
                    DismissingMessage(state: .rising, title: "Before you began", message: "There were no habits yet on this day.")
                case .failed(let failure):
                    StateMessage(failure: failure, isCompact: true, retry: model.retry)
                case .loaded(let content):
                    loaded(content)
                }
            }
        }
        .notice(model.notice, onDismiss: model.dismissNotice)
        .task { await model.observe() }
    }

    private var subtitle: String {
        let date = Wording.dayMonthYear(model.day)
        return model.state.value.map { "\(date). \($0.summary)" } ?? date
    }

    private func loaded(_ content: DayContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(content.habits) { entry in
                Button {
                    entry.isLit ? haptics?.putOut() : haptics?.caught()
                    Task { await model.toggle(entry.id) }
                } label: { row(entry) }
                    .buttonStyle(PressStyle())
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(entry.isLit ? "Marks it as not done" : "Marks it as done")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(environment.motion(Motion.fade), value: content)
    }

    private func row(_ entry: DayEntry) -> some View {
        HStack(spacing: Metrics.medium) {
            LightDisc(diameter: Metrics.moon, warmth: entry.part.warmth, level: entry.progress, filling: .phase)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name).textStyle(.body).foregroundStyle(palette.text.color)
                Text(entry.detail).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
    }
}

#if DEBUG
#Preview("Loaded") { PreviewStage(.loaded) { DaySheet(model: $0.day($0.today - 3), onDismissed: {}) } }
#Preview("Loading") { PreviewStage(.loading) { DaySheet(model: $0.day($0.today - 3), onDismissed: {}) } }
#Preview("Empty") { PreviewStage(.empty) { DaySheet(model: $0.day($0.today - 3), onDismissed: {}) } }
#Preview("Failed") { PreviewStage(.error) { DaySheet(model: $0.day($0.today - 3), onDismissed: {}) } }
#endif
