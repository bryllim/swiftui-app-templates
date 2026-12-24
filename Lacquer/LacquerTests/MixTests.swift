import Foundation
import Testing
@testable import Lacquer

@MainActor
struct MixTests {
    private let first = Mix(id: UUID(), title: "One", tracks: ["lamplit/1", "low-water/1", "two-rivers/2"], made: Stage.evening)
    private let second = Mix(id: UUID(), title: "Two", tracks: ["small-fires/1"], made: Stage.evening)

    private func stage() async -> Stage {
        let stage = Stage(Library(mixes: [first, second]))
        await stage.app.shelf.load()
        await stage.app.mixes.load()
        return stage
    }

    @Test func aNewMixFacesYouAndIsSaved() async throws {
        let stage = await stage(), mixes = stage.app.mixes
        mixes.facing = 1
        let mix = mixes.make("  Sunday  ", tracks: ["lamplit/2"])
        #expect(mix.title == "Sunday" && mixes.current == mix)
        #expect(try await stage.saved().mixes == [mix, first, second])
    }

    @Test func namesAreTidied() {
        #expect(MixesViewModel.tidy("   ") == "New mix")
        #expect(MixesViewModel.tidy(String(repeating: "a", count: 90)).count == Mix.longestTitle)
    }

    @Test func deletingCanBeUndoneInPlace() async throws {
        let stage = await stage()
        stage.app.mixes.delete(first.id)
        #expect(try await stage.saved().mixes == [second])
        #expect(stage.app.undo.offer?.text == "Deleted One")
        stage.app.undo.undo()
        #expect(try await stage.saved().mixes == [first, second])
        #expect(stage.app.undo.offer == nil)
        stage.app.mixes.delete(first.id)
        stage.app.mixes.delete(second.id)
        #expect(stage.app.mixes.state.isEmpty)
    }

    @Test func removingATrackCanBeUndone() async throws {
        let stage = await stage()
        stage.app.mixes.remove(first.rows[1].id, from: first.id)
        #expect(stage.app.mixes.mix(first.id)?.tracks == ["lamplit/1", "two-rivers/2"])
        stage.app.undo.undo()
        #expect(try await stage.saved().mixes[0] == first)
    }

    @Test func tracksLeftOffInThePickerCanBePutBack() async throws {
        let stage = await stage()
        stage.app.mixes.setTracks(["low-water/1", "lamplit/5"], of: first.id)
        #expect(stage.app.undo.offer?.text == "Removed 2 tracks")
        stage.app.undo.undo()
        #expect(try await stage.saved().mixes[0] == first)
        stage.app.mixes.setTracks(first.tracks + ["lamplit/5"], of: first.id)
        #expect(stage.app.undo.offer == nil, "adding takes nothing away")
    }

    @Test func mixesMoveAlongTheShelf() async throws {
        let stage = await stage()
        stage.app.mixes.shift(first.id, by: 1)
        #expect(stage.app.mixes.facing == 1)
        stage.app.mixes.shift(first.id, by: 1)
        #expect(try await stage.saved().mixes == [second, first])
    }

    @Test func aMixOnTheDeckIsRenamedThere() async {
        let stage = await stage(), record = stage.app.mixes.records[0]
        await stage.play(record)
        #expect(stage.player.album?.title == "One")
        stage.app.mixes.rename(first.id, to: "Uno")
        #expect(stage.player.album?.title == "Uno")
    }

    @Test func aChangeThatCannotBeSavedSaysSo() async {
        let stage = Stage(Library(mixes: [first]), canWrite: false)
        await stage.app.mixes.load()
        stage.app.mixes.rename(first.id, to: "Uno")
        await stage.app.mixes.settled()
        #expect(stage.app.mixes.isUnsaved && stage.app.mixes.mixes[0].title == "Uno")
    }

    // MARK: The record it makes

    @Test func bothSidesTogetherAreTheMix() {
        let index = TrackIndex(Catalogue.albums), tracks = Catalogue.albums.flatMap { $0.tracks.prefix(2) }.map(\.id)
        let record = index.press(Mix(id: UUID(), title: "All", tracks: tracks + ["no/such"], made: Stage.evening))
        #expect(record.tracks.map(\.id) == tracks)
        let a = record.sideA.reduce(0) { $0 + $1.seconds }, b = record.sideB.reduce(0) { $0 + $1.seconds }
        #expect(abs(a - b) < 180, "turned over near the middle")
    }

    @Test func coloursPourTogether() throws {
        let blue = Catalogue.lowWater.pressing, red = Catalogue.smallFires.pressing
        #expect(Colourway.mixing([], seed: 1) == nil)
        let one = try #require(Colourway.mixing([(blue, 100)], seed: 1))
        #expect(one.tint.blue > one.tint.red, "one record's colour stays its own")
        let mostlyRed = try #require(Colourway.mixing([(blue, 10), (red, 300)], seed: 1)), mostlyBlue = try #require(Colourway.mixing([(blue, 300), (red, 10)], seed: 1))
        #expect(mostlyRed.tint.red > mostlyRed.tint.blue && mostlyBlue.tint.blue > mostlyBlue.tint.red)
        #expect(Colourway.mixing([(blue, 90), (red, 90)], seed: 1) == Colourway.mixing([(blue, 90), (red, 90)], seed: 1))
    }
}
