import SwiftUI

enum AppTab: String, CaseIterable, Identifiable, Sendable {
    case home, year, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Today"
        case .year: "Year"
        case .settings: "Settings"
        }
    }

    var icon: Icon {
        switch self {
        case .home: .disc
        case .year: .dots
        case .settings: .sliders
        }
    }
}

enum SheetRoute: Hashable, Identifiable, Sendable {
    case create
    case edit(Habit.ID)
    case arrange
    case day(Day)
    case confirmDelete(Habit.ID, name: String, days: Int)
    case confirmClear(days: Int)
    case confirmStartOver

    var id: Self { self }
}

/// What is on screen in front of what. Screens ask for destinations; `RootView` presents them.
@MainActor
@Observable
final class Router {
    var tab = AppTab.home
    /// Home shows its habits one at a time or as a list. Kept here so it survives a change of tab.
    var isHomeList = false
    /// A habit home should bring into view, now or when it next appears.
    var homeFocus: Habit.ID?
    /// A habit the year should be narrowed to when it next appears.
    var yearChoice: Habit.ID?
    var detail: Habit.ID?
    var sheet: SheetRoute?

    func openHabit(_ id: Habit.ID) {
        detail = id
    }

    /// Goes to Today and brings a new habit into view, wherever it was added from.
    func welcome(_ id: Habit.ID) {
        detail = nil
        tab = .home
        homeFocus = id
    }
}
