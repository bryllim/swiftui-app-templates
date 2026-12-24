import Foundation

/// The composition root: the one place that decides which repository, clock and reminder the app runs on.
@MainActor
final class AppEnvironment {
    let repository: any GardenRepository
    let time: any TimeSource
    let router = Router()
    let haptics = Haptics()
    let chime = Chime()
    let notices: NoticeViewModel
    let appearance: AppearanceViewModel
    let focus: FocusViewModel
    let garden: GardenViewModel
    let patterns: PatternsViewModel
    let projects: ProjectsViewModel
    let settings: SettingsViewModel

    init(repository: any GardenRepository, time: any TimeSource, reminder: any Reminder = SilentReminder()) {
        self.repository = repository
        self.time = time
        notices = NoticeViewModel(repository: repository)
        appearance = AppearanceViewModel(repository: repository)
        focus = FocusViewModel(repository: repository, time: time, notices: notices, reminder: reminder)
        garden = GardenViewModel(repository: repository, time: time)
        patterns = PatternsViewModel(repository: repository, time: time)
        projects = ProjectsViewModel(repository: repository, time: time, notices: notices)
        settings = SettingsViewModel(repository: repository, notices: notices, reminder: reminder)
    }

    func session(_ id: Session.ID) -> SessionViewModel {
        SessionViewModel(id, repository: repository, time: time, notices: notices)
    }

    func projectForm(_ mode: ProjectFormViewModel.Mode) -> ProjectFormViewModel {
        ProjectFormViewModel(mode, repository: repository, notices: notices)
    }

    /// The app as shipped: a file on disk, seeded with the samples on first launch.
    /// To start empty instead, seed with `Garden()`.
    static func live() -> AppEnvironment {
        let time = SystemTime()
        let repository = FileGardenRepository(url: FileGardenRepository.defaultURL) {
            SampleGarden.make(now: time.now, timeZone: time.timeZone)
        }
        return AppEnvironment(repository: repository, time: time, reminder: SystemReminder())
    }
}
