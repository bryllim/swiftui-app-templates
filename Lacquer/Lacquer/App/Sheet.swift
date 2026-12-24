import SwiftUI

/// Everything that can slide up over a screen.
enum Sheet: Hashable, Identifiable {
    case queue, sleep
    case track(Track.ID)
    case mix(Mix.ID)
    /// Adds tracks to a mix.
    case pick(Mix.ID)
    /// Starts a mix, with some tracks already on it.
    case newMix([Track.ID])
    /// Asks before a damaged library is put aside.
    case startOver

    var id: Self { self }
}

/// Puts the right sheet up, and hands it what it needs.
struct SheetHost: View {
    var app: AppEnvironment
    @Binding var sheet: Sheet?
    /// Puts everything away and shows the shelf.
    var goToShelf: () -> Void
    /// A mix has just been made or added to.
    var showMix: (Mix.ID) -> Void

    var body: some View {
        if let sheet {
            view(sheet).id(sheet)
                .task(id: sheet) { if app.mixes.state.isLoading { await app.mixes.load() } }
        }
    }

    @ViewBuilder private func view(_ sheet: Sheet) -> some View {
        let library = Readiness(app.shelf.state), mixes = Readiness(app.mixes.state)
        switch sheet {
        case .startOver: StartOverSheet(begin: startOver, onDismissed: { close(sheet) })
        case .queue: QueueSheet(player: app.player, readiness: library, retry: reload, goToShelf: { close(sheet); goToShelf() }, onDismissed: { close(sheet) })
        case .sleep: SleepSheet(player: app.player, readiness: library, retry: reload, goToShelf: { close(sheet); goToShelf() }, onDismissed: { close(sheet) })
        case .track(let track):
            TrackSheet(track: track, player: app.player, mixes: app.mixes, readiness: library, retry: reload, makeMix: { self.sheet = .newMix([track]) }, onDismissed: { close(sheet) })
        case .mix(let mix): MixSheet(mix: mix, mixes: app.mixes, readiness: mixes, retry: reload, addTracks: { self.sheet = .pick(mix) }, onDismissed: { close(sheet) })
        case .pick(let mix): PickSheet(mix: mix, mixes: app.mixes, readiness: mixes, retry: reload, finish: showMix, onDismissed: { close(sheet) })
        case .newMix(let tracks): PickSheet(first: tracks, mixes: app.mixes, readiness: mixes, retry: reload, finish: showMix, onDismissed: { close(sheet) })
        }
    }

    /// Only if it is still this one: another may have taken its place while it was sliding away.
    private func close(_ old: Sheet) { if sheet == old { sheet = nil } }

    private func startOver() async -> Bool {
        guard await app.shelf.startOver() else { return false }
        await app.reload()
        return true
    }

    private func reload() {
        Task {
            await app.reload()
            if app.mixes.state.value == nil { await app.mixes.load() }
        }
    }
}
