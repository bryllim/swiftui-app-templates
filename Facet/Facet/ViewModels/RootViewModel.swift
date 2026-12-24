import Foundation
import Observation

/// The settings that apply to the whole window rather than to one screen.
@MainActor
@Observable
final class RootViewModel: ScreenModel {
    private(set) var appearance = AppearanceChoice.system
    private(set) var hapticsEnabled = true

    let repository: any LibraryRepository
    private var stagedAppearance: AppearanceChoice?

    init(repository: any LibraryRepository) {
        self.repository = repository
    }

    /// A library that cannot be read is reported by the screens; here the defaults stand.
    func load() async {
        guard let settings = try? await repository.library().settings else { return }
        appearance = stagedAppearance ?? settings.appearance
        hapticsEnabled = settings.hapticsEnabled
    }

    /// Overrides the saved appearance for this launch only.
    func stage(_ appearance: AppearanceChoice) {
        stagedAppearance = appearance
        self.appearance = appearance
    }
}
