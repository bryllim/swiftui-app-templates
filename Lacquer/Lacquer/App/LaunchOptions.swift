#if DEBUG
import SwiftUI

/// The states a launch argument or a preview can ask a screen for.
enum StagedState: String, CaseIterable, Sendable { case loading, empty, error, damaged, loaded }

/// Launch arguments, so that any screen in any state is one launch away:
/// `-screen player -state loaded -appearance dark -album 2 -deck playing`. README.md lists them all.
struct LaunchOptions {
    private var values: [String: String] = [:]

    init(arguments: [String]) {
        for (index, argument) in arguments.enumerated() where argument.hasPrefix("-") && index + 1 < arguments.count {
            values[String(argument.dropFirst())] = arguments[index + 1]
        }
    }

    var scheme: ColorScheme? {
        switch values["appearance"] {
        case "dark": .dark
        case "light": .light
        default: nil
        }
    }

    private func number(_ name: String) -> Int? { values[name].flatMap(Int.init) }
    private var isMuted: Bool { values["sound"] == "off" }

    /// Asking for a state uses a library in memory, so nothing saved on the phone is touched. It also uses a player that only keeps
    /// time, unless `-sound off` asks for the real one with its volume at nothing.
    @MainActor func makeEnvironment() -> AppEnvironment {
        let isStaged = ["state", "deck", "sheet", "album", "saving"].contains { values[$0] != nil } || values["screen"] == "player"
        let app = isStaged ? stage() : .live(isMuted: isMuted)
        app.opening.isPlayerOpen = values["screen"] == "player"
        app.shelf.isList = values["screen"] == "list"
        app.shelf.search = values["search"] ?? ""
        app.opening.place = values["screen"].flatMap { name in Place.allCases.first { $0.rawValue.lowercased() == name } } ?? .shelf
        app.opening.sheet = sheet
        return app
    }

    private var sheet: Sheet? {
        switch values["sheet"] {
        case "queue": .queue
        case "sleep": .sleep
        case "track": .track(album.tracks[0].id)
        case "mix": .mix(SampleLibrary.make().mixes[0].id)
        case "pick": .pick(SampleLibrary.make().mixes[0].id)
        case "newmix": .newMix([])
        case "startover": .startOver
        default: nil
        }
    }

    private var album: Album { Catalogue.albums[min(max(number("album") ?? 0, 0), Catalogue.albums.count - 1)] }

    /// `-deck` is none, waiting, playing, finished or failing.
    @MainActor private func stage() -> AppEnvironment {
        let state = StagedState(rawValue: values["state"] ?? "") ?? .loaded, deck = values["deck"] ?? (values["screen"] == "player" ? "playing" : "none")
        var library = state == .empty ? Library() : SampleLibrary.make()
        library.facing = album.id
        // An empty library still has its records, except when it is the shelf itself that is being looked at.
        if state == .empty, values["screen"] == nil || values["screen"] == "shelf" || values["screen"] == "list" { library.removed = Set(Catalogue.albums.map(\.id)) }
        if deck != "none", state == .loaded {
            library.queue.play(album.tracks.map(\.id), startingAt: min(max(number("track") ?? 1, 0), album.tracks.count - 1))
            library.position = values["at"].flatMap(Double.init) ?? 48
        }
        let behaviour: MockLibraryRepository.Behaviour = switch state {
        case .loading: .stalled
        // The shelf always asks once, and mixes, listening and sheets once more. After that, trying again works.
        case .error: .failing(times: values["sheet"] != nil || ["mixes", "listening"].contains(values["screen"]) ? 2 : 1)
        case .damaged: .damaged
        case .empty, .loaded: .normal
        }
        let repository = MockLibraryRepository(library, behaviour: behaviour, canWrite: values["saving"] != "failing")
        let app = AppEnvironment(repository: repository, recordPlayer: player(refuses: deck == "failing"))
        if ["playing", "failing", "finished"].contains(deck) {
            app.shelf.onceLoaded {
                app.player.play()
                if deck == "finished" { while app.player.phase != .finished { app.player.next() } }
            }
        }
        return app
    }

    @MainActor private func player(refuses: Bool) -> any RecordPlayer {
        #if os(iOS)
        if isMuted, !refuses { return DeckPlayer(isMuted: true) }
        #endif
        let player = SilentPlayer()
        player.refusesToPlay = refuses
        return player
    }
}

/// Puts the whole app in a preview, as it would be with these launch arguments.
struct PreviewStage: View {
    @State private var app: AppEnvironment
    private var scheme: ColorScheme

    init(_ arguments: String, scheme: ColorScheme) {
        _app = State(initialValue: LaunchOptions(arguments: arguments.split(separator: " ").map(String.init)).makeEnvironment())
        self.scheme = scheme
    }

    var body: some View { RootView(app: app).lacquerPalette().preferredColorScheme(scheme) }
}
#endif
