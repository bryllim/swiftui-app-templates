import Foundation

/// The composition root: the one place that decides which repository and clock the
/// app runs on, and the factory for screens that come and go.
@MainActor
final class AppEnvironment {
    let repository: any HabitRepository
    let time: any TimeSource
    let router = Router()
    let haptics = Haptics()

    let root: RootViewModel
    let home: HomeViewModel
    let year: YearViewModel
    let settings: SettingsViewModel

    init(repository: any HabitRepository, time: any TimeSource) {
        self.repository = repository
        self.time = time
        root = RootViewModel(repository: repository)
        home = HomeViewModel(repository: repository, time: time)
        year = YearViewModel(repository: repository, time: time)
        settings = SettingsViewModel(repository: repository, time: time)
    }

    /// The app as shipped: a file on disk, seeded with the samples on first launch.
    /// To start empty instead, seed with `Journal()`.
    static func live() -> AppEnvironment {
        let time = SystemTime()
        let repository = FileHabitRepository(url: FileHabitRepository.defaultURL) {
            let today = time.dayClock(rolloverHour: LumenSettings().rolloverHour).day(at: time.now)
            return SampleJournal.make(today: today, timeZone: time.timeZone)
        }
        return AppEnvironment(repository: repository, time: time)
    }

    func detail(_ id: Habit.ID) -> HabitDetailViewModel {
        HabitDetailViewModel(habitID: id, repository: repository, time: time)
    }

    func form(_ mode: HabitFormViewModel.Mode) -> HabitFormViewModel {
        HabitFormViewModel(mode: mode, repository: repository, time: time)
    }

    func day(_ day: Day) -> DayViewModel {
        DayViewModel(day: day, repository: repository, time: time)
    }

    func arrange() -> ArrangeViewModel {
        ArrangeViewModel(repository: repository)
    }
}
