import Foundation

/// The composition root: the one place that decides which repository and clock the app runs on.
@MainActor
final class AppEnvironment {
    let desk: Desk
    let haptics = Haptics()

    let root: RootViewModel
    let now: NowViewModel
    let plan: PlanViewModel
    let pack: PackViewModel

    init(repository: any TripRepository, time: any TimeSource) {
        desk = Desk(repository: repository, time: time)
        root = RootViewModel(desk: desk)
        now = NowViewModel(desk: desk)
        plan = PlanViewModel(desk: desk)
        pack = PackViewModel(desk: desk)
    }

    /// Reads the three screens again, for when another trip is opened. Sheets are about the open trip, so they go with it.
    func reload() async {
        await now.load()
        await plan.load()
        await pack.load()
    }

    /// The app as shipped: a file on disk, seeded with the samples on first launch.
    /// To start empty instead, seed with `Logbook()`.
    static func live() -> AppEnvironment {
        let time = SystemTime()
        let repository = FileTripRepository(url: FileTripRepository.defaultURL) { SampleTrips.make(today: time.today) }
        return AppEnvironment(repository: repository, time: time)
    }
}
