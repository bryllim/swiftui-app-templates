#if DEBUG
import SwiftUI

/// Debug launch arguments, for reaching any screen in any state without tapping.
/// The README lists them.
struct LaunchOptions {
    static let current = LaunchOptions(ProcessInfo.processInfo.arguments)

    private let values: [String: String]

    init(_ arguments: [String]) {
        var values: [String: String] = [:]
        for (name, value) in zip(arguments, arguments.dropFirst()) where name.hasPrefix("-") {
            values[String(name.dropFirst())] = value
        }
        self.values = values
    }

    @MainActor
    func launch() -> Launch {
        var launch = Launch()
        let clock = AppClock.live
        // Without a state or scenario the app runs on its real file, so persistence can be tested.
        if values["state"] != nil || values["scenario"] != nil {
            let state = values["state"].flatMap(DemoState.init) ?? .loaded
            let scenario = values["scenario"].flatMap(SeedLedger.Scenario.init) ?? .steady
            launch.repository = state.repository(today: clock.today, scenario: scenario)
        }
        if values["reset"] == "yes" {
            try? FileManager.default.removeItem(at: FileLedgerRepository.defaultURL)
        }
        launch.appearance = values["appearance"].flatMap { ["light": .light, "dark": .dark][$0] }
        launch.width = values["width"].flatMap(Double.init).map { CGFloat($0) }
        let screen = values["screen"] ?? ""
        launch.tab = AppTab(rawValue: screen) ?? .home
        launch.showsMonth = screen == "month"
        launch.showsGallery = screen == "pearl"
        launch.sheet = sheet(named: screen, isMissing: values["state"] == DemoState.empty.rawValue)
        if values["renderIcon"] == "yes" { IconArtwork.export() }
        return launch
    }

    /// Forms have no blank version of their own. Their empty state is an entry that no longer exists.
    private func sheet(named screen: String, isMissing: Bool) -> SheetRoute? {
        let missing = UUID()
        switch screen {
        case "add": return .transaction(isMissing ? missing : nil)
        case "category": return .category(isMissing ? missing : Category.groceries.id)
        case "newCategory": return .category(nil)
        case "bill": return .bill(isMissing ? missing : nil)
        case "goal": return .goal(isMissing ? missing : nil)
        case "savings": return .savings(isMissing ? missing : SeedLedger.firstGoalID)
        case "reached": return .savings(SeedLedger.reachedGoalID)
        case "plan": return .plan
        default: return nil
        }
    }
}
#endif
