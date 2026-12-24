import Foundation
import Observation

@MainActor
@Observable
final class SettingsViewModel {
    /// `empty` means nothing has been logged yet. The controls still work then, so read `preferences`, not the state.
    private(set) var state: LoadState<Preferences> = .loading
    private(set) var preferences = Preferences()
    private(set) var notice: String?
    private let context: AppContext

    init(context: AppContext) { self.context = context }

    func load() async {
        if state.needsSkeleton { state = .loading }
        do {
            let preferences = try await context.repository.preferences()
            let hasLogged = try await hasLoggedASet()
            self.preferences = preferences
            state = hasLogged ? .loaded(preferences) : .empty
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    func setUnit(_ unit: WeightUnit) async { await change { $0.unit = unit } }
    func setBar(_ bar: Weight) async { await change { $0.bar = bar } }

    func changeRest(by steps: Int) async {
        await change {
            $0.restForNewLifts = min(max($0.restForNewLifts + Double(steps) * RoutineItem.restStep, RoutineItem.restRange.lowerBound),
                                     RoutineItem.restRange.upperBound)
        }
    }

    func setAlerts(_ on: Bool) async {
        if on, await !context.alerts.requestPermission() {
            notice = "Notifications are off for Klang. Turn them on in the Settings app first."
            return
        }
        await change { $0.alertsWhenRestEnds = on }
    }

    /// A set in the unfinished session counts: it was lifted under these settings.
    private func hasLoggedASet() async throws -> Bool {
        if try await !context.repository.sessions().isEmpty { return true }
        return try await context.repository.activeSession()?.session.allSets.isEmpty == false
    }

    private func change(_ edit: (inout Preferences) -> Void) async {
        guard state.value != nil || state.isEmpty else { return }
        let before = preferences
        var after = before
        edit(&after)
        show(after)
        do {
            try await context.repository.save(after)
            notice = nil
        } catch {
            show(before)
            notice = FailureCopy.unsaved
        }
    }

    private func show(_ new: Preferences) {
        preferences = new
        if !state.isEmpty { state = .loaded(new) }
    }
}
