import SwiftUI

/// How the app looks, counts and feels.
struct SettingsSheet: View {
    @State private var model: SettingsViewModel
    var onClose: () -> Void

    @Environment(\.palette) private var palette

    init(model: SettingsViewModel, onClose: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.onClose = onClose
    }

    var body: some View {
        BottomSheet(title: model.isChoosingCurrency ? "Add up money in" : "Settings", isTall: model.isChoosingCurrency,
                    onBack: model.isChoosingCurrency ? { model.isChoosingCurrency = false } : nil, onDismissed: onClose) {
            SheetStage(model: model, height: 460) { bones } page: { settings in
                if model.isChoosingCurrency {
                    CurrencyList(chosen: settings.currency) { code in
                        model.isChoosingCurrency = false
                        set(\.currency, code)
                    }
                } else {
                    page(settings)
                }
            }
        }
        .task { await model.observe() }
    }

    private func page(_ settings: Settings) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            group("Appearance", Settings.Appearance.allCases, settings.appearance, \.appearance) {
                switch $0 {
                case .system: "Automatic"
                case .light: "Light"
                case .dark: "Dark"
                }
            }
            group("Clock", Settings.Clock.allCases, settings.clock, \.clock) {
                switch $0 {
                case .system: "Automatic"
                case .twelve: "6:05 pm"
                case .twentyFour: "18:05"
                }
            }
            group("Distance", Settings.Units.allCases, settings.units, \.units) { $0 == .kilometres ? "Kilometres" : "Miles" }
            ChoiceRow(title: "Money", value: Currency.find(settings.currency)?.name) { model.isChoosingCurrency = true }.padding(.top, Metrics.medium)
            CheckRow(title: "Haptics", isDone: settings.hapticsEnabled) { set(\.hapticsEnabled, !settings.hapticsEnabled) }.hairline(leading: 40)
            Text("Trips are kept on this phone and go nowhere else.").textStyle(.caption).foregroundStyle(palette.textQuiet.color).padding(.top, Metrics.medium)
        }
    }

    private func group<Choice: Hashable & Sendable>(_ title: String, _ choices: [Choice], _ chosen: Choice, _ path: WritableKeyPath<Settings, Choice> & Sendable,
                                                    name: @escaping (Choice) -> String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).textStyle(.bodyStrong).foregroundStyle(palette.text.color).accessibilityAddTraits(.isHeader)
            ScaleChoice(label: title, choices: choices, chosen: chosen, title: name) { set(path, $0) }
        }
        .padding(.bottom, 26)
    }

    private func set<Value: Sendable>(_ path: WritableKeyPath<Settings, Value> & Sendable, _ value: Value) { Task { await model.set(path, value) } }

    private var bones: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(["Appearance", "Clock", "Distance"], id: \.self) { title in
                SkeletonBar(title, .bodyStrong)
                HStack(spacing: 40) { ForEach(["Automatic", "Light", "Dark"], id: \.self) { SkeletonBar($0, .body) } }.frame(minHeight: 48).padding(.bottom, 26)
            }
        }
    }
}

#if DEBUG
#Preview("Settings, dark") { PreviewStage(.now, sheets: [.settings]) }
#Preview("Settings, light") { PreviewStage(.now, sheets: [.settings], scheme: .light) }
#Preview("Settings, loading, dark") { PreviewStage(.now, .loading, sheets: [.settings]) }
#Preview("Settings, loading, light") { PreviewStage(.now, .loading, sheets: [.settings], scheme: .light) }
#Preview("Settings, error, dark") { PreviewStage(.now, .error, sheets: [.settings]) }
#Preview("Settings, error, light") { PreviewStage(.now, .error, sheets: [.settings], scheme: .light) }
#endif
