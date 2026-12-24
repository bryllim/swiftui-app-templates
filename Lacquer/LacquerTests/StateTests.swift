import Foundation
import Testing
@testable import Lacquer

/// Loading, empty, loaded, failed and back, for everything that loads.
@MainActor
struct StateTests {
    @Test func theShelfRecoversOnRetry() async {
        let stage = Stage(Library(), .failing(times: 1))
        #expect(stage.app.shelf.state.isLoading)
        await stage.app.shelf.load()
        #expect(stage.app.shelf.state.failure == .passing)
        await stage.app.shelf.load()
        #expect(stage.app.shelf.albums.count == Catalogue.albums.count)
    }

    @Test func mixesAndListeningRecoverToo() async {
        let stage = Stage(SampleLibrary.make(now: Stage.evening), .failing(times: 2))
        await stage.app.mixes.load()
        await stage.app.listening.load()
        #expect(stage.app.mixes.state.isFailed && stage.app.listening.state.isFailed)
        await stage.app.mixes.load()
        await stage.app.listening.load()
        #expect(stage.app.mixes.mixes.count == 3 && stage.app.listening.state.value?.discs.isEmpty == false)
    }

    @Test func aFailureAfterwardsKeepsWhatIsOnScreenOutOfReach() async {
        let stage = Stage(Library(), .stalled), loading = Task { await stage.app.shelf.load() }
        try? await Task.sleep(for: .milliseconds(60))
        #expect(stage.app.shelf.state.isLoading)
        loading.cancel()
        await loading.value
        #expect(stage.app.shelf.state.isLoading, "leaving is not a failure")
    }

    @Test func anEmptyShelfCanBeFilledAgain() async throws {
        let stage = Stage(Library(removed: Set(Catalogue.albums.map(\.id))))
        await stage.app.shelf.load()
        await stage.app.mixes.load()
        await stage.app.listening.load()
        #expect(stage.app.shelf.state.isEmpty && stage.app.mixes.state.isEmpty && stage.app.listening.state.isEmpty)
        await stage.app.shelf.putBack()
        #expect(stage.app.shelf.albums == Catalogue.albums)
        #expect(try await stage.saved().removed.isEmpty)
    }

    @Test func searchLooksAtRecordsMakersAndTracks() async {
        let stage = Stage()
        await stage.app.shelf.load()
        let shelf = stage.app.shelf
        for (words, album) in [("lamplit", "lamplit"), ("teodor", "lamplit"), (Catalogue.nightFerry.tracks[1].title, "night-ferry")] {
            shelf.search = "  \(words) "
            #expect(shelf.found.map(\.id).contains(album), "\(words)")
        }
        shelf.search = "kazoo"
        #expect(shelf.found.isEmpty)
        shelf.search = " "
        #expect(shelf.found.count == shelf.albums.count)
    }

    @Test func theShelfRemembersWhoWasFacing() async throws {
        let stage = Stage()
        await stage.app.shelf.load()
        stage.app.shelf.facing = 5
        #expect(await eventually { true })
        for _ in 0..<100 where try await stage.repository.library().facing == nil { try await Task.sleep(for: .milliseconds(10)) }
        let next = Stage(try await stage.repository.library())
        await next.app.shelf.load()
        #expect(next.app.shelf.facing == 5)
    }

    @Test func undoIsOfferedForAWhile() async {
        let undo = UndoViewModel(patience: .milliseconds(40))
        var isBack = false
        undo.offer("Removed a thing") { isBack = true }
        #expect(await eventually { undo.offer == nil })
        undo.undo()
        #expect(!isBack, "too late")
    }

    // MARK: Launch arguments

    private func launch(_ arguments: String) -> LaunchOptions { LaunchOptions(arguments: ["Lacquer"] + arguments.split(separator: " ").map(String.init)) }

    @Test(arguments: ["loading", "empty", "error", "damaged", "loaded"]) func everyStateCanBeAskedFor(state: String) async {
        let app = launch("-state \(state) -appearance dark").makeEnvironment(), load = Task { await app.shelf.load() }
        try? await Task.sleep(for: .milliseconds(80))
        switch state {
        case "loading": #expect(app.shelf.state.isLoading)
        case "empty": #expect(await eventually { app.shelf.state.isEmpty })
        case "error": #expect(await eventually { app.shelf.state.failure == .passing })
        case "damaged": #expect(await eventually { app.shelf.state.failure == .damaged })
        default: #expect(await eventually { app.shelf.state.value != nil })
        }
        load.cancel()
    }

    @Test func theDeckCanBeAskedFor() async {
        let app = launch("-screen player -album 3 -track 2 -at 20 -deck waiting -sheet queue").makeEnvironment()
        await app.shelf.load()
        #expect(app.opening.isPlayerOpen && app.opening.sheet == .queue && app.player.phase == .waiting)
        #expect(app.player.track?.id == Catalogue.albums[3].tracks[2].id && app.player.seconds == 20)
        #expect(launch("-appearance light").scheme == .light && launch("").scheme == nil)
    }

    /// Nothing is started here, so not even a silent engine runs on the machine that tests this.
    @Test func soundOffIsTheRealPlayerWithItsVolumeAtNothing() {
        #expect(DeckPlayer(isMuted: true).volume == 0)
        #expect(DeckPlayer().volume > 0)
    }
}
