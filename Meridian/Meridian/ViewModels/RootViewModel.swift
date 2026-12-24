import Foundation
import Observation

enum AppTab: Int, CaseIterable, Identifiable, Sendable {
    case now, plan, pack

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .now: "Now"
        case .plan: "Plan"
        case .pack: "Pack"
        }
    }
}

/// Everything that can lie over a screen. A new thing has no identifier yet.
enum Sheet: Hashable, Identifiable, Sendable {
    case trips
    case tripForm(Trip.ID?)
    case item(TripItem.ID)
    case itemForm(TripItem.ID?, on: Day?)
    case papers
    case bag(Bag.ID?)
    case thing(Bag.Thing.ID?, bag: Bag.ID?)
    case money
    case expense(Expense.ID?)
    case converter
    case settings
    case startOver

    var id: Self { self }
}

/// What applies to the whole window: which screen is up, what lies over it, and the settings.
@MainActor
@Observable
final class RootViewModel: EditingModel {
    var state = LoadState<Settings>.loading
    let desk: Desk
    var tab = AppTab.now
    /// Back to front. Only the last can be touched.
    private(set) var sheets: [Sheet] = []
    private var stagedAppearance: Settings.Appearance?

    init(desk: Desk) { self.desk = desk }

    /// A file that cannot be read is reported by the screens. Here the defaults stand.
    var settings: Settings {
        var settings = state.value ?? Settings()
        if let stagedAppearance { settings.appearance = stagedAppearance }
        return settings
    }

    func content(from logbook: Logbook) -> Settings? { logbook.settings }

    func show(_ sheet: Sheet) {
        guard !sheets.contains(sheet) else { return }
        sheets.append(sheet)
    }

    func close(_ sheet: Sheet) { sheets.removeAll { $0 == sheet } }

    /// Opens a trip, on the first screen, with nothing over it.
    func open(_ trip: Trip.ID) {
        desk.chosen = trip
        tab = .now
    }

    /// Puts the file that cannot be read aside and begins with no trips.
    func startOver() async -> Bool {
        let isDone = await perform { try await desk.repository.startOver() }
        if isDone { desk.chosen = nil }
        return isDone
    }

    /// Overrides the saved appearance for this launch only.
    func stage(_ appearance: Settings.Appearance) { stagedAppearance = appearance }
}
