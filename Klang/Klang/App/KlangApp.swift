import SwiftUI

@main
struct KlangApp: App {
    @State private var model: AppModel

    init() {
        #if DEBUG
        _model = State(initialValue: LaunchOptions.current.makeModel())
        #else
        _model = State(initialValue: AppModel(context: .live))
        #endif
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            LaunchOptions.current.wrap(RootView(model: model))
            #else
            RootView(model: model)
            #endif
        }
    }
}

extension AppContext {
    /// The real thing: a file on disk, seeded the first time the app is opened.
    static var live: AppContext {
        AppContext(
            repository: FileWorkoutRepository(url: FileWorkoutRepository.defaultURL) {
                SeedData.make(now: Date(), calendar: .current)
            },
            screen: SystemScreenAwake(), alerts: LocalRestAlerts()
        )
    }
}
