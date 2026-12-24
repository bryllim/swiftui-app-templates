import Foundation
import Observation

/// The settings, each saved as it is changed.
@MainActor
@Observable
final class SettingsViewModel: ScreenModel {
    private(set) var state = LoadState<FacetSettings>.loading
    private(set) var problem: LoadFailure?
    let repository: any LibraryRepository

    static let newPerDay = 0...50
    static let newStep = 2

    init(repository: any LibraryRepository) {
        self.repository = repository
    }

    func load() async {
        do {
            state = .loaded(try await repository.library().settings)
        } catch {
            state.fail(error)
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    /// Shows the change at once and takes it back if it could not be kept.
    func set<Value: Sendable>(_ setting: WritableKeyPath<FacetSettings, Value> & Sendable, to value: Value) async {
        guard let before = state.value else { return }
        var next = before
        next[keyPath: setting] = value
        state = .loaded(next)
        do {
            try await repository.update { $0.settings[keyPath: setting] = value }
            problem = nil
        } catch {
            state = .loaded(before)
            problem = LoadFailure(error)
        }
    }
}
