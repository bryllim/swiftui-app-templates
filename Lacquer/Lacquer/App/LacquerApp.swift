import SwiftUI

@main
struct LacquerApp: App {
    @State private var app: AppEnvironment
    private let scheme: ColorScheme?

    init() {
        assert(Typeface.isAvailable, "Bricolage Grotesque is not in the app. Check UIAppFonts in project.yml.")
        #if DEBUG
        let options = LaunchOptions(arguments: ProcessInfo.processInfo.arguments)
        _app = State(initialValue: options.makeEnvironment())
        scheme = options.scheme
        #else
        _app = State(initialValue: .live())
        scheme = nil
        #endif
    }

    var body: some Scene {
        WindowGroup { RootView(app: app).lacquerPalette().preferredColorScheme(scheme) }
    }
}
