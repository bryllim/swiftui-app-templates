import Foundation
import Observation

struct SettingsContent: Hashable, Sendable {
    var settings: LumenSettings
    var habitCount: Int
    var dayCount: Int
}

@MainActor
@Observable
final class SettingsViewModel: ScreenModel {
    /// `.empty` still carries working settings; it means there are no habits yet.
    private(set) var state: LoadState<SettingsContent> = .loading
    private(set) var settings = LumenSettings()
    private(set) var notice: Notice?

    let repository: any HabitRepository
    private let time: any TimeSource

    init(repository: any HabitRepository, time: any TimeSource) {
        self.repository = repository
        self.time = time
    }

    func load() async {
        do {
            let journal = try await repository.journal()
            settings = journal.settings
            state = journal.habits.isEmpty ? .empty : .loaded(SettingsContent(
                settings: journal.settings, habitCount: journal.habits.count,
                dayCount: journal.habits.reduce(0) { $0 + $1.lightings.count }))
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    func change(_ edit: @escaping @Sendable (inout LumenSettings) -> Void) async {
        do {
            settings = try await repository.updateSettings(edit)
        } catch {
            notice = Notice("Lumen couldn't save that setting. It's back as it was.")
            await load()
        }
    }

    @discardableResult
    func removeEverything() async -> Bool {
        await replace(with: [])
    }

    func addSamples() async {
        let today = time.dayClock(rolloverHour: settings.rolloverHour).day(at: time.now)
        await replace(with: SampleJournal.make(today: today, progress: .none, timeZone: time.timeZone).habits)
    }

    func dismissNotice() {
        notice = nil
    }

    @discardableResult
    private func replace(with habits: [Habit]) async -> Bool {
        do {
            try await repository.replaceHabits(with: habits)
            await load()
            return true
        } catch {
            notice = Notice("Lumen couldn't do that. Your habits are as they were.")
            return false
        }
    }
}
