import SwiftUI

@main
struct MeridianApp: App {
    @State private var app: AppEnvironment

    init() {
        FontCheck.run()
        #if DEBUG
        let app = LaunchOptions(arguments: ProcessInfo.processInfo.arguments).makeEnvironment()
        #else
        let app = AppEnvironment.live()
        #endif
        _app = State(initialValue: app)
    }

    var body: some Scene {
        WindowGroup {
            RootView(app: app).meridianPalette().preferredColorScheme(scheme)
        }
    }

    private var scheme: ColorScheme? {
        switch app.root.settings.appearance {
        case .system: nil
        case .dark: .dark
        case .light: .light
        }
    }
}
