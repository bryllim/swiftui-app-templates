import SwiftUI

struct SettingsScreen: View {
    var model: SettingsViewModel
    var router: Router
    var pebble: Pebble

    @Environment(\.self) private var environment

    var body: some View {
        SandPage(router: router, pebble: pebble) {
            LoadingStage(isLoading: isLoading) {
                SettingsRows(settings: BasaltSettings(), model: model, onProjects: {})
            } content: {
                switch model.state {
                // Settings have a value from the start, so there is no empty one.
                case .loading, .empty: Color.clear
                case .failed(let failure):
                    StateMessage(failure: failure, retry: model.retry) { router.sheet = .startOver }
                case .loaded(let settings):
                    SettingsRows(settings: settings, model: model) {
                        withAnimation(environment.motion(Motion.settle)) { router.place = .projects }
                    }
                }
            }
        }
        .task { await model.observe() }
    }

    private var isLoading: Bool { if case .loading = model.state { true } else { false } }
}

private struct SettingsRows: View {
    var settings: BasaltSettings
    var model: SettingsViewModel
    var onProjects: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        ScrollPage(title: Place.settings.title) {
            number("Session", \.focusMinutes, BasaltSettings.focusChoices)
            number("Break", \.restMinutes, BasaltSettings.restChoices)
            number("Long break", \.longRestMinutes, BasaltSettings.longRestChoices)
            number("Long break after", \.longRestEvery, BasaltSettings.longRestEveryChoices, words: Wording.longRest, spoken: Wording.longRest)
            number("Daily aim", \.dailyAim, BasaltSettings.dailyAimChoices) { $0 == 0 ? "None" : Wording.duration($0) } spoken: {
                $0 == 0 ? "None" : Wording.spokenDuration($0)
            }
            group {
                heading("When time is up")
                WordChoice(label: "When time is up", options: Ending.allCases, selected: settings.ending, words: Wording.ending) { choice in
                    Task { await model.set(\.ending, to: choice) }
                }
                StoneSwitch(title: "Notify me if Basalt is closed", isOn: settings.notifies) { isOn in Task { await model.setNotifies(isOn) } }
                if model.isRefused {
                    Text("Notifications are turned off for Basalt. You can allow them in the Settings app.")
                        .textStyle(.caption).foregroundStyle(palette.textQuiet.color).layOnSand(palette)
                        .padding(.bottom, 12)
                }
            }
            group {
                heading("Appearance")
                WordChoice(label: "Appearance", options: AppearanceChoice.allCases, selected: settings.appearance, words: Wording.appearance) { choice in
                    Task { await model.set(\.appearance, to: choice) }
                }
            }
            group {
                Button(action: onProjects) {
                    PairRow(title: Place.projects.title, value: "\(model.openProjects)").frame(minHeight: 48)
                }
                .buttonStyle(PressStyle())
            }
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).textStyle(.body).foregroundStyle(palette.text.color).layOnSand(palette).accessibilityAddTraits(.isHeader).padding(.top, 4)
    }

    private func group(@ViewBuilder _ rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SandLine().padding(.bottom, 14)
            rows()
        }
        .padding(.top, 16)
    }

    private func number(_ title: String, _ path: WritableKeyPath<BasaltSettings, Int> & Sendable, _ values: [Int],
                        words: @escaping (Int) -> String = Wording.duration, spoken: @escaping (Int) -> String = Wording.spokenDuration) -> some View {
        SettingRow(title: title, values: values, stored: settings[keyPath: path], words: words, spoken: spoken) { value in
            Task { await model.set(path, to: value) }
        }
    }
}

/// Follows the finger by itself, and saves once when it has gone.
private struct SettingRow: View {
    var title: String
    var values: [Int]
    var stored: Int
    var words: (Int) -> String
    var spoken: (Int) -> String
    var onSettled: (Int) -> Void

    @State private var moving: Int?

    var body: some View {
        NumberRow(title: title, values: values, value: Binding { moving ?? stored } set: { moving = $0 }, onSettled: onSettled, words: words, spoken: spoken)
            .onChange(of: stored) { _, _ in moving = nil }
    }
}

#if DEBUG
#Preview("Settings, dark") { PreviewStage(.loaded, arguments: ["-screen", "settings"]) { RootView(app: $0) } }
#Preview("Settings, light") { PreviewStage(.loaded, scheme: .light, arguments: ["-screen", "settings"]) { RootView(app: $0) } }
#Preview("Settings, loading, dark") { PreviewStage(.loading, arguments: ["-screen", "settings"]) { RootView(app: $0) } }
#Preview("Settings, loading, light") { PreviewStage(.loading, scheme: .light, arguments: ["-screen", "settings"]) { RootView(app: $0) } }
#Preview("Settings, error, dark") { PreviewStage(.error, arguments: ["-screen", "settings"]) { RootView(app: $0) } }
#Preview("Settings, error, light") { PreviewStage(.error, scheme: .light, arguments: ["-screen", "settings"]) { RootView(app: $0) } }
#endif
