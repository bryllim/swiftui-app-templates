import SwiftUI

/// Home, and whatever is open over it.
struct RootView: View {
    let app: AppEnvironment

    @Environment(\.self) private var environment

    var body: some View {
        let router = app.router
        ZStack {
            HomeScreen(model: app.home, router: router).hiddenFromVoiceOver(router.showsPlaces || router.sheet != nil)
            if router.showsPlaces {
                PlacesScreen(model: app.places, router: router)
                    .hiddenFromVoiceOver(router.sheet != nil)
                    .transition(environment.accessibilityReduceMotion ? .opacity : .move(edge: .bottom))
                    .zIndex(1)
            }
            switch router.sheet {
            case .search:
                SearchSheet(model: app.search, onDismissed: { router.sheet = nil }, onChosen: arrive).zIndex(2)
            case .settings:
                SettingsSheet(model: app.settings, onDismissed: { router.sheet = nil }, onAdd: { router.sheet = .search }, onStartOver: { router.sheet = .startOver }).zIndex(2)
            case .startOver:
                StartOverSheet(confirm: startOver, onDismissed: { router.sheet = nil }).zIndex(2)
            case nil: EmptyView()
            }
        }
        .environment(app.sky)
        .environment(\.studio, app.studio)
        .environment(\.haptics, app.haptics)
        .task { await app.sky.follow() }
        .onMemoryWarning { app.sky.trim() }
    }

    private func startOver() async -> Bool {
        guard await app.home.startOver() else { return false }
        await app.places.load()
        return true
    }

    /// A place has been added: everything over the window goes away, and its cloud forms.
    private func arrive() {
        app.search.query = ""
        withAnimation(environment.motion(Motion.settle)) {
            app.router.sheet = nil
            app.router.showsPlaces = false
        }
    }
}
