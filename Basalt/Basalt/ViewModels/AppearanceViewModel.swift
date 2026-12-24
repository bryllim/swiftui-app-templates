import Observation

/// The settings that apply to the whole window and not to one screen.
@MainActor
@Observable
final class AppearanceViewModel {
    private(set) var choice = AppearanceChoice.system
    private(set) var ending = Ending.both

    private let repository: any GardenRepository
    private var staged: AppearanceChoice?
    private var saved: AppearanceChoice?

    init(repository: any GardenRepository) {
        self.repository = repository
    }

    func observe() async {
        let changes = await repository.changes()
        await load()
        for await _ in changes { await load() }
    }

    /// A garden that cannot be read is reported by the screens; here the defaults stand.
    private func load() async {
        guard let settings = try? await repository.garden().settings else { return }
        // Changing it in Settings counts for more than what was asked for at launch.
        if let saved, saved != settings.appearance { staged = nil }
        saved = settings.appearance
        choice = staged ?? settings.appearance
        ending = settings.ending
    }

    /// Overrides the saved appearance until it is changed.
    func stage(_ choice: AppearanceChoice) {
        staged = choice
        self.choice = choice
    }
}
