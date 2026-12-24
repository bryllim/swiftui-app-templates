import Foundation
import Observation

/// Every setting. A change is shown at once, saved, and taken back if it cannot be.
@MainActor
@Observable
final class SettingsViewModel {
    private(set) var state = LoadState<BasaltSettings>.loading
    private(set) var openProjects = 0
    /// The person said no to notifications, in the system's own question or later in its settings.
    private(set) var isRefused = false

    private let repository: any GardenRepository
    private let notices: NoticeViewModel
    private let reminder: any Reminder

    init(repository: any GardenRepository, notices: NoticeViewModel, reminder: any Reminder) {
        self.repository = repository
        self.notices = notices
        self.reminder = reminder
    }

    func observe() async {
        let changes = await repository.changes()
        await load()
        for await _ in changes { await load() }
    }

    func load() async {
        do {
            let garden = try await repository.garden()
            openProjects = garden.openProjects.count
            state = .loaded(garden.settings)
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    func set<Value: Sendable & Equatable>(_ path: WritableKeyPath<BasaltSettings, Value> & Sendable, to value: Value) async {
        guard var settings = state.value, settings[keyPath: path] != value else { return }
        settings[keyPath: path] = value
        state = .loaded(settings)
        do {
            try await repository.update { $0.settings[keyPath: path] = value }
        } catch {
            notices.say("That didn't save. Try it once more.")
            await load()
        }
    }

    /// Turning it on is what asks the system, and nothing else in the app does.
    func setNotifies(_ isOn: Bool) async {
        isRefused = false
        if isOn, await !reminder.ask() {
            isRefused = true
            return
        }
        if !isOn { await reminder.cancel() }
        await set(\.notifies, to: isOn)
    }
}
