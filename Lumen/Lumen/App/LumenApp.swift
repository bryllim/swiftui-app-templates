import SwiftUI

@main
struct LumenApp: App {
    @State private var app: AppEnvironment

    init() {
        FontCheck.run()
        #if DEBUG
        let options = LaunchOptions(arguments: ProcessInfo.processInfo.arguments)
        let app = options.makeEnvironment()
        options.route(app)
        options.exportIconIfAsked()
        #else
        let app = AppEnvironment.live()
        #endif
        _app = State(initialValue: app)
    }

    var body: some Scene {
        WindowGroup {
            RootView(app: app)
                .lumenPalette()
                .preferredColorScheme(scheme)
        }
    }

    private var scheme: ColorScheme? {
        switch app.root.appearance {
        case .system: nil
        case .dark: .dark
        case .light: .light
        }
    }
}
