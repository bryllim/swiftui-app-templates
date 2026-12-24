import SwiftUI

@main
struct VellumApp: App {
    private let journal: Journal
    private let options: LaunchOptions

    init() {
        #if DEBUG
        let missing = Typeface.missing()
        assert(missing.isEmpty, "Fonts not registered: \(missing.joined(separator: ", "))")
        let launch = LaunchOptions.read()
        options = launch.options
        journal = launch.journal ?? .live()
        #else
        options = LaunchOptions()
        journal = .live()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootScreen(journal: journal, options: options)
                .preferredColorScheme(options.appearance)
        }
    }
}
