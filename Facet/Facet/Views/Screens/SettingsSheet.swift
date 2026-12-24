import SwiftUI

/// The few things that can be set. Each is kept the moment it is changed.
struct SettingsSheet: View {
    @State var model: SettingsViewModel
    var onDismissed: () -> Void

    var body: some View {
        BottomSheet(title: "Settings", onDismissed: onDismissed) {
            SheetStates(state: model.state, gone: LoadFailure(RepositoryError.unavailable), retry: model.retry) {
                SettingsSkeleton()
            } content: { settings in
                SettingsFields(model: model, settings: settings)
            }
        } footer: {
            EmptyView()
        }
        .task { await model.observe() }
    }
}

private struct SettingsFields: View {
    let model: SettingsViewModel
    var settings: FacetSettings

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProblemLine(problem: model.problem)
            StepLine(name: "New cards a day", detail: "In each deck", value: "\(settings.newPerDay)",
                     less: step(\.newPerDay, by: -SettingsViewModel.newStep, in: SettingsViewModel.newPerDay),
                     more: step(\.newPerDay, by: SettingsViewModel.newStep, in: SettingsViewModel.newPerDay))
            rule
            StepLine(name: "A new day starts at", detail: "Reviews before then count for the evening before", value: Wording.hour(settings.rolloverHour),
                     less: step(\.rolloverHour, by: -1, in: DayClock.rolloverRange), more: step(\.rolloverHour, by: 1, in: DayClock.rolloverRange))
            rule
            choice("Appearance", AppearanceChoice.allCases.map { .init(id: $0, title: Wording.appearance($0)) }, \.appearance)
            rule
            choice("Touch feedback", [.init(id: true, title: "On"), .init(id: false, title: "Off")], \.hapticsEnabled)
        }
        .animation(Motion.focus, value: model.problem)
    }

    private var rule: some View { Rectangle().fill(palette.hairline.color).frame(height: 1) }

    private func choice<Value: Hashable & Sendable>(_ name: String, _ options: [WordChoice<Value>.Option],
                                                    _ path: WritableKeyPath<FacetSettings, Value> & Sendable) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).textStyle(.body).foregroundStyle(palette.text.color)
            WordChoice(name: name, options: options, selection: Binding { settings[keyPath: path] } set: { value in
                Task { await model.set(path, to: value) }
            })
        }
        .padding(.vertical, 12)
    }

    private func step(_ path: WritableKeyPath<FacetSettings, Int> & Sendable, by amount: Int, in range: ClosedRange<Int>) -> (() -> Void)? {
        let next = settings[keyPath: path] + amount
        guard range.contains(next) else { return nil }
        return { Task { await model.set(path, to: next) } }
    }
}

private struct SettingsSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach([("New cards a day", "In each deck"), ("A new day starts at", "Reviews before then count for the evening before"),
                     ("Appearance", "Automatic  Light  Dark"), ("Touch feedback", "On  Off")], id: \.0) { name, detail in
                VStack(alignment: .leading, spacing: 6) {
                    SkeletonText(name, .body)
                    SkeletonText(detail, .caption)
                }
                .padding(.vertical, 15)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

#if DEBUG
#Preview("Loaded") { PreviewStage(.loaded) { app in SettingsSheet(model: app.settings()) {} } }
#Preview("Loaded, light") { PreviewStage(.loaded, scheme: .light) { app in SettingsSheet(model: app.settings()) {} } }
#Preview("Loading") { PreviewStage(.loading) { app in SettingsSheet(model: app.settings()) {} } }
#Preview("Error, light") { PreviewStage(.error, scheme: .light) { app in SettingsSheet(model: app.settings()) {} } }
#endif
