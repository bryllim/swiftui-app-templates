import SwiftUI

@main
struct PearlApp: App {
    private let launch: Launch

    init() {
        FontBook.register()
        #if DEBUG
        launch = LaunchOptions.current.launch()
        #else
        launch = Launch()
        #endif
        launch.warmUp()
    }

    var body: some Scene {
        WindowGroup {
            RootView(launch: launch)
        }
    }
}

/// What the app starts with. Release builds always use the defaults.
@MainActor
struct Launch {
    var repository: any LedgerRepository = FileLedgerRepository(url: FileLedgerRepository.defaultURL) {
        SeedLedger.make(today: AppClock.live.today)
    }
    var clock = AppClock.live
    var tab = AppTab.home
    var showsMonth = false
    var sheet: SheetRoute?
    var appearance: ColorScheme?
    /// Lays the app out in a narrower column, to check small phones on a big one.
    var width: CGFloat?
    var showsGallery = false

    /// Starts reading the ledger before there is a window to show it in, so the first frame that can
    /// carry figures usually does.
    func warmUp() {
        guard let files = repository as? FileLedgerRepository else { return }
        // A failure here is not lost: the screen asks again and shows it.
        Task(priority: .userInitiated) { _ = try? await files.ledger() }
    }
}
