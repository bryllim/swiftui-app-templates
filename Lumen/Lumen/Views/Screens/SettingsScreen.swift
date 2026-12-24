import SwiftUI

/// The few things worth changing, led by when the day ends.
struct SettingsScreen: View {
    var model: SettingsViewModel

    @Environment(Router.self) private var router
    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    var body: some View {
        LoadingStage(isLoading: model.state.isLoading) {
            page { SettingsSkeleton() }.scrollDisabled(true)
        } content: {
            switch model.state {
            case .loading:
                EmptyView()
            case .failed(let failure):
                StateMessage(failure: failure, retry: model.retry) { router.sheet = .confirmStartOver }
            case .empty, .loaded:
                page { controls }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .notice(model.notice, onDismiss: model.dismissNotice)
        .task { await model.observe() }
    }

    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView {
            content()
                .padding(.horizontal, Metrics.margin)
                .padding(.top, Metrics.small + 10)
                .padding(.bottom, Metrics.wide)
        }
        .scrollIndicators(.hidden)
        .mask { EdgeFade() }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: Metrics.wide) {
            Text("Settings").textStyle(.heading).foregroundStyle(palette.text.color)
                .accessibilityAddTraits(.isHeader)
            dayEnd
            ChoiceGroup(title: "Appearance") {
                WordChoice(options: AppearanceChoice.allCases, selection: binding(\.appearance)) { choice in
                    switch choice {
                    case .system: "Automatic"
                    case .dark: "Dark"
                    case .light: "Light"
                    }
                }
            }
            ChoiceGroup(title: "Weeks begin on") {
                WordChoice(options: [Weekday.monday, .saturday, .sunday], selection: binding(\.firstWeekday)) {
                    Wording.name($0)
                }
            }
            LightToggle(title: "Haptics", detail: "A tap when a light comes on", isOn: binding(\.hapticsEnabled))
            VStack(alignment: .leading, spacing: 0) {
                if let content = model.state.value {
                    LineRow("Reorder habits") { router.sheet = .arrange }
                    LineRow("Delete everything") { router.sheet = .confirmClear(days: content.dayCount) }
                } else {
                    LineRow("Add a habit") { router.sheet = .create }
                    LineRow("Add the sample habits") { Task { await model.addSamples() } }
                }
            }
        }
    }

    /// The one setting that changes what the app records, so it gets the room.
    private var dayEnd: some View {
        let hour = model.settings.rolloverHour
        return VStack(alignment: .leading, spacing: 0) {
            Text(Wording.capitalised(Wording.hour(hour)))
                .textStyle(.figure).foregroundStyle(palette.text.color)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText(value: Double(hour)))
                .animation(environment.motion(Motion.settle), value: hour)
                // Large figures carry their own margin; this lines the stroke up with the text.
                .offset(x: -4)
            LightTrack(count: DayClock.rolloverRange.count, index: binding(\.rolloverHour), label: "When the day ends",
                       name: Wording.hour, warmth: { _ in 0 })
                .padding(.vertical, Metrics.small)
            Text(hour == 0 ? "When your day ends, the same as the calendar."
                 : "When your day ends. Anything you do before then counts for the day before.")
                .textStyle(.body).foregroundStyle(palette.textQuiet.color)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func binding<Value: Sendable>(_ path: WritableKeyPath<LumenSettings, Value> & Sendable) -> Binding<Value> {
        Binding { model.settings[keyPath: path] } set: { value in
            Task { await model.change { $0[keyPath: path] = value } }
        }
    }
}

#if DEBUG
#Preview("Loaded") { PreviewStage(.loaded) { SettingsScreen(model: $0.settings) } }
#Preview("Loading") { PreviewStage(.loading) { SettingsScreen(model: $0.settings) } }
#Preview("Empty") { PreviewStage(.empty) { SettingsScreen(model: $0.settings) } }
#Preview("Failed") { PreviewStage(.error) { SettingsScreen(model: $0.settings) } }
#endif
