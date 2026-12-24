import SwiftUI

/// Stacks the current tab, a habit's detail, and any sheet, in that order, all in one room.
struct RootView: View {
    let app: AppEnvironment

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    var body: some View {
        @Bindable var router = app.router
        ZStack {
            tabs(selection: $router.tab)
                .hiddenFromVoiceOver(router.detail != nil || router.sheet != nil)
            if let id = router.detail {
                HabitDetailHost(model: app.detail(id), known: app.home.state.value?.all.first { $0.id == id }) { router.detail = nil }
                    .id(id)
                    .hiddenFromVoiceOver(router.sheet != nil)
            }
            if let sheet = router.sheet {
                SheetHost(route: sheet, app: app).id(sheet)
            }
        }
        .environment(router)
        .environment(\.haptics, app.haptics)
        .task { await app.root.observe() }
        .onChange(of: app.root.hapticsEnabled, initial: true) { _, isOn in app.haptics.isEnabled = isOn }
    }

    private func tabs(selection: Binding<AppTab>) -> some View {
        ZStack {
            switch selection.wrappedValue {
            case .home: HomeScreen(model: app.home).transition(.blurFade)
            case .year: YearScreen(model: app.year).transition(.blurFade)
            case .settings: SettingsScreen(model: app.settings).transition(.blurFade)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) { NavBar(selection: selection) }
        .background { Room(brightness: day.brightness, warmth: day.warmth) }
        // The keyboard belongs to sheets and detail; the tabs behind them should not jump.
        .ignoresSafeArea(.keyboard)
    }

    /// How light the room is, on every tab.
    private var day: (brightness: Double, warmth: Double) {
        guard let content = app.home.state.value else { return (0, 0.5) }
        return (content.brightness, content.warmth)
    }
}

/// Owns the detail view model for as long as the detail is open.
private struct HabitDetailHost: View {
    @State var model: HabitDetailViewModel
    var known: HomeHabit?
    var onClosed: () -> Void

    var body: some View {
        HabitDetailScreen(model: model, known: known, onClosed: onClosed)
    }
}

private struct SheetHost: View {
    var route: SheetRoute
    var app: AppEnvironment

    var body: some View {
        switch route {
        case .create:
            HabitFormSheet(model: app.form(.create), onCreated: app.router.welcome, onDismissed: close)
        case .edit(let id):
            HabitFormSheet(model: app.form(.edit(id)), known: known.first { $0.id == id }, onCreated: app.router.welcome, onDismissed: close)
        case .arrange:
            ArrangeSheet(model: app.arrange(), expected: known.map(\.name), onDismissed: close)
        case .day(let day):
            DaySheet(model: app.day(day), expected: known.map(\.name), onDismissed: close)
        case .confirmDelete(let id, let name, let days):
            ConfirmSheet(title: "Delete this habit?",
                         message: Wording.deletion(of: name, days: days),
                         confirmTitle: "Delete", cancelTitle: "Keep it") {
                guard await app.detail(id).delete() else { return false }
                app.router.detail = nil
                return true
            } onDismissed: { close() }
        case .confirmClear(let days):
            ConfirmSheet(title: "Delete everything?",
                         message: "Every habit and \(Wording.plural(days, "recorded day")) will be deleted. There's no undo.",
                         confirmTitle: "Delete everything", cancelTitle: "Keep it all") {
                await app.settings.removeEverything()
            } onDismissed: { close() }
        case .confirmStartOver:
            ConfirmSheet(title: "Start a new journal?",
                         message: "Lumen will open with no habits. The old file is kept on this phone, but the habits in it won't be shown.",
                         confirmTitle: "Start a new journal", cancelTitle: "Not now") {
                await app.home.startOver()
            } onDismissed: { close() }
        }
    }

    /// Today has nearly always loaded by the time a sheet opens over it, so what a sheet
    /// is about to show can be given room before the sheet has read it for itself.
    private var known: [HomeHabit] { app.home.state.value?.all ?? [] }

    private func close() {
        app.router.sheet = nil
    }
}

/// Screens come into focus rather than sliding past each other.
private struct BlurFade: ViewModifier {
    var amount: Double

    func body(content: Content) -> some View {
        content.opacity(1 - amount).blur(radius: amount * 12)
    }
}

extension AnyTransition {
    static var blurFade: AnyTransition { .modifier(active: BlurFade(amount: 1), identity: BlurFade(amount: 0)) }
}

#if DEBUG
#Preview("App") { PreviewStage(.loaded) { RootView(app: $0) } }
#endif
