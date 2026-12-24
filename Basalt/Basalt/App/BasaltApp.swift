import SwiftUI

@main
struct BasaltApp: App {
    @State private var app: AppEnvironment

    init() {
        #if DEBUG
        let options = LaunchOptions(arguments: ProcessInfo.processInfo.arguments)
        options.exportIconIfAsked()
        let app = options.makeEnvironment()
        #else
        let app = AppEnvironment.live()
        #endif
        _app = State(initialValue: app)
    }

    var body: some Scene {
        WindowGroup {
            RootView(app: app)
                .basaltPalette()
                .preferredColorScheme(scheme)
                .task { await app.appearance.observe() }
        }
    }

    private var scheme: ColorScheme? {
        switch app.appearance.choice {
        case .system: nil
        case .dark: .dark
        case .light: .light
        }
    }
}
