import Lapidary
import SwiftUI

@main
struct FacetApp: App {
    @State private var app: AppEnvironment
    private let staging: RootView.Staging

    init() {
        FontCheck.run()
        #if DEBUG
        let options = LaunchOptions(arguments: ProcessInfo.processInfo.arguments)
        let app = options.makeEnvironment()
        options.route(app)
        staging = options.staging
        let usesMetal = options.usesMetal
        #else
        let app = AppEnvironment.live()
        staging = RootView.Staging()
        let usesMetal = true
        #endif
        // Compiling the shader takes a fifth of a second or more. The first stones are traced without it if need be.
        if usesMetal { Task.detached(priority: .userInitiated) { MetalTracer.prepare() } }
        _app = State(initialValue: app)
    }

    var body: some Scene {
        WindowGroup {
            RootView(app: app, staging: staging)
                .facetPalette()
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
