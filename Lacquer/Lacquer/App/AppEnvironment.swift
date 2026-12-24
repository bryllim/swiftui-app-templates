import Foundation

/// The one place that decides what the app runs on.
@MainActor
final class AppEnvironment {
    /// What to show first. Always the shelf, except when a launch argument or a preview says otherwise.
    struct Opening {
        var place = Place.shelf
        var isPlayerOpen = false
        var sheet: Sheet?
    }

    let player: PlayerViewModel
    let shelf: ShelfViewModel
    let mixes: MixesViewModel
    let listening: ListeningViewModel
    let undo: UndoViewModel
    let haptics = Haptics()
    var opening = Opening()

    init(repository: any LibraryRepository, recordPlayer: any RecordPlayer, card: any NowPlayingCard = NoCard(), now: @escaping () -> Date = { Date() }) {
        let undo = UndoViewModel(), player = PlayerViewModel(player: recordPlayer, repository: repository, card: card, undo: undo, now: now)
        (self.undo, self.player) = (undo, player)
        shelf = ShelfViewModel(repository: repository) { player.restore(albums: $0, library: $1) }
        mixes = MixesViewModel(repository: repository, undo: undo, now: now) { player.refresh($0) }
        listening = ListeningViewModel(repository: repository, now: now)
    }

    /// Trying again tries everything that failed, wherever it was asked for, because it is all one file.
    func reload() async {
        if shelf.state.isFailed { await shelf.load() }
        if mixes.state.isFailed { await mixes.load() }
        if listening.state.isFailed { await listening.load() }
    }

    /// The app as shipped. The first time, there is a full shelf, a few mixes and a month of listening, and nothing on the deck.
    /// `isMuted` runs the real player with its volume at nothing.
    static func live(isMuted: Bool = false) -> AppEnvironment {
        #if os(iOS)
        AppEnvironment(repository: FileLibraryRepository.standard { SampleLibrary.make() }, recordPlayer: DeckPlayer(isMuted: isMuted), card: SystemNowPlayingCard())
        #else
        AppEnvironment(repository: MockLibraryRepository(), recordPlayer: SilentPlayer())
        #endif
    }
}
