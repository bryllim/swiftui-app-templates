import SwiftUI

@main
struct CirrusApp: App {
    @State private var app: AppEnvironment
    private let scheme: ColorScheme?

    init() {
        FontBook.check()
        #if DEBUG
        let options = LaunchOptions(arguments: ProcessInfo.processInfo.arguments)
        let app = options.makeEnvironment()
        options.route(app)
        scheme = options.scheme
        #else
        let app = AppEnvironment.live()
        scheme = nil
        #endif
        _app = State(initialValue: app)
    }

    var body: some Scene {
        WindowGroup {
            RootView(app: app)
                .coloursStatusBar()
                .preferredColorScheme(scheme)
        }
    }
}
