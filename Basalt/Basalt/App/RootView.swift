import SwiftUI

/// Shows one place at a time, any sheet over it, and the one line that says something went wrong or can be undone.
struct RootView: View {
    var app: AppEnvironment

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack(alignment: .top) {
            palette.ground.color.ignoresSafeArea()
            place
                // The keyboard belongs to the sheets; what lies behind them should not jump.
                .ignoresSafeArea(.keyboard)
                .hiddenFromVoiceOver(app.router.sheet != nil)
            if let route = app.router.sheet {
                SheetHost(route: route, app: app) { app.router.sheet = nil }.id(route)
            }
            if let notice = app.notices.current {
                NoticeLine(notice: notice, onUndo: { Task { await app.notices.undo() } }, onEnd: { app.notices.dismiss(notice.id) })
                    .padding(.top, Metrics.small)
                    .id(notice.id)
                    .transition(.blurFade)
            }
        }
        .animation(environment.motion(Motion.settle), value: app.notices.current)
        .environment(\.haptics, app.haptics)
        .statusBarHidden(app.focus.phase == .working && app.router.place == .home)
        .task { await app.focus.observe() }
        .onChange(of: scenePhase) { _, phase in
            // Time went on while the app was away, so the session may be over.
            if phase == .active { Task { await app.focus.settle() } }
        }
        .onChange(of: app.focus.endings) { _, _ in
            if app.appearance.ending.hasSound { app.chime.play() }
            if app.appearance.ending.hasHaptic { app.haptics.finished() }
        }
    }

    private var pebble: Pebble { app.focus.project?.stone ?? .egg }

    @ViewBuilder
    private var place: some View {
        switch app.router.place {
        case .home: HomeScreen(model: app.focus, router: app.router).transition(.blurFade)
        case .garden: GardenScreen(model: app.garden, router: app.router, pebble: pebble, onStart: goHome).transition(.blurFade)
        case .patterns: PatternsScreen(model: app.patterns, router: app.router, pebble: pebble) { goHome(nil) }.transition(.blurFade)
        case .projects: ProjectsScreen(model: app.projects, router: app.router, pebble: pebble).transition(.blurFade)
        case .settings: SettingsScreen(model: app.settings, router: app.router, pebble: pebble).transition(.blurFade)
        }
    }

    /// Back to the stone, with a project already chosen if one was meant.
    private func goHome(_ project: Project.ID?) {
        withAnimation(environment.motion(Motion.settle)) { app.router.place = .home }
        if let project { Task { await app.focus.choose(project) } }
    }
}

private struct SheetHost: View {
    var route: SheetRoute
    var app: AppEnvironment
    var onDismissed: () -> Void

    var body: some View {
        switch route {
        case .session(let id): SessionSheet(model: app.session(id), onDismissed: onDismissed)
        case .note(let id): NoteSheet(model: app.session(id), onDismissed: onDismissed)
        case .project(let mode): ProjectSheet(model: app.projectForm(mode), onDismissed: onDismissed)
        case .gardenFilter: GardenFilterSheet(model: app.garden, onDismissed: onDismissed)
        case .startOver: StartOverSheet(model: app.focus, onDismissed: onDismissed)
        }
    }
}
