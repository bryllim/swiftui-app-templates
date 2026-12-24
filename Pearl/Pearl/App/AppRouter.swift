import Foundation
import Observation

enum AppTab: String, CaseIterable, Identifiable, Sendable {
    case home, budgets, activity

    var id: Self { self }
    var title: String { rawValue.capitalized }
}

/// Everything that opens over the tabs.
enum SheetRoute: Identifiable, Hashable, Sendable {
    case transaction(UUID?)
    case category(UUID?)
    case bill(UUID?)
    case goal(UUID?)
    case savings(UUID)
    case plan

    var id: Self { self }
}

@MainActor
@Observable
final class AppRouter {
    var tab: AppTab
    /// The month day by day, opened over Home.
    var showsMonth: Bool
    var sheet: SheetRoute?

    init(tab: AppTab = .home, showsMonth: Bool = false, sheet: SheetRoute? = nil) {
        self.tab = tab
        self.showsMonth = showsMonth
        self.sheet = sheet
    }

    func open(_ route: SheetRoute) { sheet = route }
    func closeSheet() { sheet = nil }
}
