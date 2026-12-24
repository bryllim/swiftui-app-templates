import Foundation
import Testing
@testable import Lacquer

@MainActor
struct PlayerTests {
    private let album = Catalogue.lamplit

    @Test func playingLowersTheNeedleOnTheRightTrack() async {
        let stage = Stage()
        await stage.play(album, from: 2)
        #expect(stage.player.isPlaying && stage.player.track?.id == album.tracks[2].id && stage.deck.track?.id == album.tracks[2].id)
        #expect(stage.player.album?.id == album.id && stage.player.side == album.side(of: album.tracks[2].id))
        stage.pass(12)
        #expect(stage.player.seconds == 12)
    }

    @Test func fortyFiveRunsFasterFromWhereItIs() async throws {
        let stage = Stage()
        await stage.play(album)
        stage.pass(10)
        stage.player.setSpeed(.fortyFive)
        stage.pass(10)
        #expect(abs(stage.player.seconds - 23.5) < 1e-6)
        #expect(try await stage.saved().speed == .fortyFive)
    }

    @Test func oneTrackLeadsToTheNextAndTheLastToTheEnd() async {
        let stage = Stage()
        await stage.play(album)
        for track in album.tracks.dropFirst() {
            stage.deck.onEnd?()
            #expect(stage.player.track?.id == track.id)
            #expect(await eventually { stage.deck.isRunning && stage.deck.track?.id == track.id })
        }
        stage.deck.onEnd?()
        #expect(stage.player.phase == .finished && stage.player.seconds == album.tracks.last?.seconds)
        stage.player.play()
        #expect(stage.player.track?.id == album.tracks[0].id && stage.player.isPlaying, "playing again begins at the beginning")
    }

    @Test func previousGoesToTheStartFirst() async {
        let stage = Stage()
        await stage.play(album, from: 1)
        stage.pass(10)
        stage.player.previous()
        #expect(stage.player.track?.id == album.tracks[1].id && stage.player.seconds == 0)
        stage.player.previous()
        #expect(stage.player.track?.id == album.tracks[0].id)
    }

    @Test func theNextLaunchGoesBackToTheSamePlaceWithTheNeedleUp() async throws {
        let stage = Stage()
        await stage.play(album, from: 1)
        stage.pass(37)
        stage.player.pause()
        let saved = try await stage.saved(), next = Stage(saved)
        await next.app.shelf.load()
        #expect(next.player.phase == .waiting && !next.deck.isRunning, "it never starts by itself")
        #expect(next.player.track?.id == album.tracks[1].id && abs(next.player.seconds - 37) < 0.01)
        next.player.play()
        #expect(await eventually { next.deck.isRunning })
        next.pass(1)
        #expect(abs(next.player.seconds - 38) < 0.01)
    }

    @Test func aMixIsStillAMixAfterRelaunch() async throws {
        let mix = Mix(id: UUID(), title: "One", tracks: ["lamplit/1", "low-water/1"], made: Stage.evening), stage = Stage(Library(mixes: [mix]))
        await stage.app.shelf.load()
        await stage.app.mixes.load()
        await stage.play(stage.app.mixes.records[0], from: 1)
        let next = Stage(try await stage.saved())
        await next.app.shelf.load()
        #expect(next.player.album?.id == mix.recordID && next.player.track?.id == "low-water/1")
    }

    @Test func aRefusedSpeakerSaysSoAndTryingAgainWorks() async {
        let stage = Stage()
        stage.deck.refusesToPlay = true
        await stage.app.shelf.load()
        stage.player.play(album)
        #expect(await eventually { stage.player.phase == .failed })
        #expect(stage.player.track?.id == album.tracks[0].id, "the place is kept")
        stage.deck.refusesToPlay = false
        stage.player.play()
        #expect(stage.player.isPlaying && stage.deck.isRunning)
    }

    // MARK: Interruptions

    @Test func aCallStopsTheMusicAndGivesItBack() async {
        let stage = Stage()
        await stage.play(album)
        stage.pass(8)
        stage.deck.onInterruption?(.began)
        #expect(!stage.player.isPlaying && !stage.deck.isRunning)
        stage.pass(60)
        stage.deck.onInterruption?(.ended(mayResume: true))
        #expect(stage.player.isPlaying && stage.player.seconds == 8)
    }

    @Test func musicThatWasNotPlayingIsNotGivenBack() async {
        let stage = Stage()
        await stage.play(album)
        stage.player.pause()
        stage.deck.onInterruption?(.began)
        stage.deck.onInterruption?(.ended(mayResume: true))
        #expect(!stage.player.isPlaying)
        stage.player.play()
        stage.deck.onInterruption?(.began)
        stage.deck.onInterruption?(.ended(mayResume: false))
        #expect(!stage.player.isPlaying)
    }

    @Test func pullingTheHeadphonesOutStopsItForGood() async {
        let stage = Stage()
        await stage.play(album)
        stage.deck.onInterruption?(.unplugged)
        #expect(!stage.player.isPlaying)
        stage.deck.onInterruption?(.ended(mayResume: true))
        #expect(!stage.player.isPlaying)
    }

    // MARK: The lock screen

    @MainActor private final class Card: NowPlayingCard {
        var commands: RemoteCommands?
        var info: NowPlayingInfo?
        func connect(_ commands: RemoteCommands) { self.commands = commands }
        func show(_ info: NowPlayingInfo?) { self.info = info }
    }

    @Test func theLockScreenShowsAndSteers() async throws {
        let card = Card(), deck = SilentPlayer(room: nil), app = AppEnvironment(repository: MockLibraryRepository(), recordPlayer: deck, card: card)
        await app.shelf.load()
        app.player.play(album)
        #expect(await eventually { deck.isRunning })
        #expect(card.info?.title == album.tracks[0].title && card.info?.record.id == album.id && card.info?.rate == 1)
        let commands = try #require(card.commands)
        commands.next()
        #expect(card.info?.title == album.tracks[1].title)
        commands.seek(30)
        #expect(abs((card.info?.position ?? 0) - 30) < 0.5)
        commands.pause()
        #expect(card.info?.rate == 0 && !app.player.isPlaying)
        commands.play()
        #expect(app.player.isPlaying)
    }

    // MARK: The queue

    @Test func removingFromTheQueueCanBeUndone() async throws {
        let stage = Stage()
        await stage.play(album)
        let item = stage.player.queue.items[2]
        stage.player.remove(item.id)
        #expect(stage.app.undo.offer?.text == "Removed \(album.tracks[2].title)")
        #expect(try await stage.saved().queue.items.count == album.tracks.count - 1)
        stage.app.undo.undo()
        #expect(try await stage.saved().queue.items.map(\.track) == album.tracks.map(\.id))
        stage.player.remove(stage.player.queue.items[0].id)
        #expect(stage.player.queue.items.count == album.tracks.count, "what is playing can't be taken out")
    }

    @Test func addingToAnEmptyDeckPutsItOnWithoutPlaying() async {
        let stage = Stage()
        await stage.app.shelf.load()
        stage.player.addNext(album.tracks[3].id)
        #expect(stage.player.phase == .waiting && stage.player.track?.id == album.tracks[3].id && !stage.deck.isRunning)
    }

    // MARK: Sleep

    @Test func sleepAtTheEndOfTheTrackLiftsTheNeedle() async {
        let stage = Stage()
        await stage.play(album)
        stage.player.setSleep(.endOfTrack)
        stage.deck.onEnd?()
        #expect(!stage.player.isPlaying && stage.player.track?.id == album.tracks[1].id && stage.player.sleep == nil)
    }

    @Test func sleepAtTheEndOfTheSideWaitsForTheSide() async {
        let stage = Stage()
        await stage.play(album)
        stage.player.setSleep(.endOfSide)
        for _ in album.sideA.dropFirst() {
            stage.deck.onEnd?()
            #expect(stage.player.isPlaying)
        }
        stage.deck.onEnd?()
        #expect(!stage.player.isPlaying && stage.player.track?.id == album.sideB[0].id)
    }

    @Test func sleepAfterMinutesCountsDownAndStops() async {
        let stage = Stage()
        await stage.play(album)
        stage.player.setSleep(minutes: 15)
        #expect(stage.player.sleepMinutes(at: Stage.evening) == 15)
        #expect(stage.player.sleepMinutes(at: Stage.evening + 14 * 60 + 30) == 1)
        stage.player.setSleep(.at(Stage.evening + 0.05))
        #expect(await eventually { !stage.player.isPlaying })
        #expect(stage.player.sleep == nil)
    }

    // MARK: Listening

    @Test func onlyWhatIsHeardIsCounted() async throws {
        let stage = Stage()
        await stage.play(album)
        stage.pass(5)
        stage.player.pause()
        #expect(try await stage.saved().plays.isEmpty, "five seconds is somebody looking for something else")
        stage.pass(500)
        stage.player.play()
        stage.pass(20)
        stage.player.pause()
        let plays = try await stage.saved().plays
        #expect(plays.count == 1 && abs(plays[0].seconds - 25) < 0.01)
    }

    @Test func theMonthAddsUpByRecord() {
        func play(_ track: String, daysAgo: Double, _ seconds: Double) -> Play { Play(id: UUID(), track: track, began: Stage.evening - daysAgo * 86_400, seconds: seconds) }
        let month = ListeningMonth([play("lamplit/1", daysAgo: 1, 100), play("lamplit/2", daysAgo: 29, 50), play("low-water/1", daysAgo: 2, 400), play("lamplit/1", daysAgo: 31, 999), play("gone/1", daysAgo: 1, 9)],
                                   until: Stage.evening, index: TrackIndex(Catalogue.albums))
        #expect(month.discs.map(\.album.id) == ["low-water", "lamplit"])
        #expect(month.discs.map(\.seconds) == [400, 150] && month.discs[1].plays == 2 && month.seconds == 550)
        #expect(DiscStack.minutes(month.discs, within: 300) == 5)
        var heavy = month.discs
        heavy[0].seconds = 360_000
        #expect(DiscStack.minutes(heavy, within: 300) > 30, "discs stand for more when there is more to show")
    }
}
