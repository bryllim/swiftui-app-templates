import Foundation

/// The composition root: the one place that decides which repository and clock the app runs on, and the factory for
/// screens that come and go.
@MainActor
final class AppEnvironment {
    let repository: any LibraryRepository
    let time: any TimeSource
    let router = Router()
    let haptics = Haptics()
    let speaker: any Speaker

    let root: RootViewModel
    let home: HomeViewModel
    let decks: DecksViewModel
    let progress: ProgressViewModel
    /// What was deleted last, for as long as it can be had back.
    let bin: UndoViewModel

    init(repository: any LibraryRepository, time: any TimeSource, speaker: any Speaker = SilentSpeaker()) {
        self.repository = repository
        self.time = time
        self.speaker = speaker
        root = RootViewModel(repository: repository)
        home = HomeViewModel(repository: repository, time: time)
        decks = DecksViewModel(repository: repository, time: time)
        progress = ProgressViewModel(repository: repository, time: time)
        bin = UndoViewModel(repository: repository)
    }

    /// The app as shipped: a file on disk, seeded with the samples on first launch. To start empty, seed with `Library()`.
    static func live() -> AppEnvironment {
        let time = SystemTime()
        let repository = FileLibraryRepository(url: FileLibraryRepository.defaultURL) {
            let clock = time.dayClock(rolloverHour: FacetSettings().rolloverHour)
            return SampleLibrary.make(today: clock.day(at: time.now), clock: clock)
        }
        return AppEnvironment(repository: repository, time: time, speaker: SystemSpeaker())
    }

    // MARK: Screens that come and go

    func deck(_ route: DeckRoute, search: String = "", filter: CardFilter = .all) -> DeckViewModel {
        let model = DeckViewModel(deck: route.deck, stone: route.stone, repository: repository, time: time)
        (model.search, model.filter) = (search, filter)
        return model
    }

    func study(_ route: DeckRoute, opening: StudyViewModel.Opening = .question, mode: StudyMode? = nil) -> StudyViewModel {
        StudyViewModel(deck: route.deck, stone: route.stone, repository: repository, time: time, speaker: speaker, opening: opening, mode: mode)
    }

    func cardForm(_ deck: Deck.ID, card: Card.ID?) -> CardFormViewModel {
        CardFormViewModel(deck: deck, card: card, repository: repository, time: time)
    }

    func deckForm(_ deck: Deck.ID?) -> DeckFormViewModel {
        DeckFormViewModel(deck: deck, repository: repository, seed: UInt64.random(in: 1...9_999))
    }

    func paste(_ deck: Deck.ID) -> ImportViewModel { ImportViewModel(deck: deck, repository: repository) }

    func startOver() -> StartOverViewModel { StartOverViewModel(repository: repository) }

    func settings() -> SettingsViewModel { SettingsViewModel(repository: repository) }
}
