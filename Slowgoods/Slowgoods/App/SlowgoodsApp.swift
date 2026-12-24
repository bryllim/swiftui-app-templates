import SwiftUI

@main
struct SlowgoodsApp: App {
    @State private var app: AppModel
    private let appearance: ColorScheme?

    init() {
        let hasType = Typeface.register()
        assert(hasType, "Instrument Sans did not load")

        #if DEBUG
        let options = LaunchOptions(ProcessInfo.processInfo.arguments)
        appearance = options.appearance
        _app = State(initialValue: options.makeApp())
        #else
        appearance = nil
        _app = State(initialValue: AppModel(repository: LocalShopRepository(storage: .file(LocalShopRepository.defaultURL()), firstLaunch: .seeded())))
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView(app: app).preferredColorScheme(appearance)
        }
    }
}
