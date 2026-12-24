import Foundation
import Observation

@MainActor
@Observable
final class SettingsViewModel: EditingModel {
    var state = LoadState<Settings>.loading
    let desk: Desk
    var isChoosingCurrency = false

    init(desk: Desk) { self.desk = desk }

    func content(from logbook: Logbook) -> Settings? { logbook.settings }

    func set<Value: Sendable>(_ path: WritableKeyPath<Settings, Value> & Sendable, _ value: Value) async {
        await perform { try await desk.repository.updateSettings { $0[keyPath: path] = value } }
    }
}
