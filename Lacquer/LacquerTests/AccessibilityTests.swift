import SwiftUI
import Testing
@testable import Lacquer

/// The whole app in a window, heard as VoiceOver hears it.
@MainActor
struct AccessibilityTests {
    private func host(_ arguments: String, size: DynamicTypeSize = .large) throws -> (hosted: Hosted, app: AppEnvironment) {
        let app = LaunchOptions(arguments: ["Lacquer"] + arguments.split(separator: " ").map(String.init)).makeEnvironment()
        return (try Hosted(RootView(app: app).dynamicTypeSize(size)), app)
    }

    @Test func theShelfSaysWhatIsFacingYouAndPlaysIt() async throws {
        let (hosted, app) = try host("-state loaded -album 2")
        defer { hosted.close() }
        #expect(await hosted.hears("Lamplit by Teodor Quill"))
        let record = try #require(hosted.element("Lamplit by Teodor Quill"))
        #expect(record.value.hasPrefix("Record 3 of 8") && record.traits.contains(.adjustable) && record.actions.contains("Play"))
        try await hosted.press("Play Lamplit")
        #expect(await eventually { app.player.isPlaying && app.player.album?.id == "lamplit" })
    }

    @Test func everythingTheDeckDoesByHandHasAName() async throws {
        let (hosted, app) = try host("-screen player -album 2 -deck waiting")
        defer { hosted.close() }
        #expect(await eventually { app.player.track != nil })
        let label = "Record, \(try #require(app.player.track).title)"
        #expect(await hosted.hears(label))
        let actions = hosted.element(label)?.actions ?? []
        for name in ["Next track", "Previous track", "Forward 10 seconds", "Back 10 seconds"] { #expect(actions.contains(name)) }
        let line = try #require(hosted.element("Position in the track"))
        #expect(line.traits.contains(.adjustable) && line.value.contains("of"))
        #expect(!hosted.labels.contains("Lamplit by Teodor Quill"), "the shelf behind it is not read out")
    }

    @Test func queueRowsCanBeMovedAndTakenOutByName() async throws {
        let (hosted, app) = try host("-screen player -album 2 -deck waiting -sheet queue")
        defer { hosted.close() }
        #expect(await eventually { hosted.elements.contains { $0.actions.contains("Remove") } })
        let rows = hosted.elements.filter { $0.actions.contains("Remove") }
        #expect(rows.count == app.player.queue.upcoming.count)
        #expect(rows.allSatisfy { $0.actions.contains("Move up") && $0.actions.contains("Move down") })
        #expect(rows.first?.value.contains("Place 1 of") == true)
    }

    @Test(arguments: ["", "-screen mixes", "-screen listening", "-screen player", "-sheet queue", "-sheet sleep", "-sheet newmix", "-sheet mix", "-sheet track"])
    func everyFailureOffersAWayOnThatWorks(place: String) async throws {
        let (hosted, app) = try host("\(place) -state error -deck none")
        defer { hosted.close() }
        try await hosted.press("Try again")
        #expect(await eventually { hosted.button("Try again") == nil }, "\(hosted.labels)")
        #expect(await eventually { app.shelf.state.value != nil && !app.mixes.state.isFailed && !app.listening.state.isFailed })
    }

    @Test func aDamagedLibraryCanBeStartedOverAfterBeingAsked() async throws {
        let (hosted, app) = try host("-state damaged")
        defer { hosted.close() }
        try await hosted.press("Start a new library")
        #expect(await hosted.hears("Not now"))
        #expect(app.shelf.state.failure == .damaged, "nothing has happened yet")
        try await hosted.press("Start a new library")
        #expect(await eventually { app.shelf.state.value != nil })
        #expect(await eventually { hosted.button("Not now") == nil }, "the question goes away")
    }

    @Test(arguments: ["-screen player -deck waiting -sheet queue", "-screen player -deck waiting -sheet sleep", "-state loaded -sheet track", "-screen mixes -state loaded -sheet mix",
                      "-screen mixes -state loaded -sheet pick", "-screen mixes -state loaded -sheet newmix", "-state damaged -sheet startover", "-screen mixes -state loaded"], [DynamicTypeSize.large, .accessibility5])
    func undoCanBeReachedOverEverySheet(place: String, size: DynamicTypeSize) async throws {
        let (hosted, app) = try host(place, size: size)
        defer { hosted.close() }
        #expect(await eventually { hosted.elements.count > 2 })
        var isBack = false
        app.undo.offer("Removed a thing") { isBack = true }
        #expect(await hosted.hears("Removed a thing"), "\(hosted.labels)")
        try await hosted.press("Undo")
        #expect(isBack)
        #expect(await eventually { hosted.button("Undo") == nil })
    }

    @Test func undoInTheQueueCoversNothing() async throws {
        let (hosted, app) = try host("-screen player -album 2 -deck waiting -sheet queue")
        defer { hosted.close() }
        #expect(await eventually { hosted.elements.contains { $0.actions.contains("Remove") } })
        let removed = try #require(app.player.queue.upcoming.last), count = app.player.queue.items.count
        app.player.remove(removed.id)
        #expect(await eventually { hosted.button("Undo") != nil })
        try await Task.sleep(for: .milliseconds(900))
        let notice = try #require(hosted.button("Undo")).frame, rows = hosted.elements.filter { $0.actions.contains("Remove") }
        #expect(rows.count == app.player.queue.upcoming.count)
        #expect(rows.allSatisfy { $0.frame.maxY <= notice.minY }, "\(rows.map(\.frame)) and \(notice)")
        try await hosted.press("Undo")
        #expect(app.player.queue.items.count == count)
    }

    @Test func aPassingFailureDoesNotOfferToStartOver() async throws {
        let (hosted, _) = try host("-state error")
        defer { hosted.close() }
        #expect(await hosted.hears("Try again"))
        #expect(hosted.button("Start a new library") == nil)
    }

    @Test func loadingIsSaidOnce() async throws {
        let (hosted, _) = try host("-state loading")
        defer { hosted.close() }
        #expect(await eventually { hosted.labels.contains { $0.contains("Loading") } })
        #expect(hosted.labels.count { $0.contains("Loading") } == 1)
    }

    @Test(arguments: ["-state loaded -album 2", "-screen player -deck waiting", "-screen mixes -state loaded", "-screen player -deck waiting -sheet queue", "-screen list -state loaded"], [DynamicTypeSize.large, .accessibility5])
    func everythingThatCanBePressedIsNamedAndBigEnough(place: String, size: DynamicTypeSize) async throws {
        let (hosted, _) = try host(place, size: size)
        defer { hosted.close() }
        #expect(await eventually { hosted.elements.count > 4 })
        try await Task.sleep(for: .milliseconds(900))
        for button in hosted.elements where button.isButton {
            #expect(!button.label.isEmpty)
            #expect(button.frame.height >= 43.5 && button.frame.width >= 30, "\(button.label) is \(button.frame.size)")
        }
    }

    @Test func quietWordsAreStillFourAndAHalfToOne() {
        for palette in [Palette.day, .night] {
            for ground in [palette.ground, palette.plinth] { #expect(contrast(palette.quiet, on: ground) >= 4.5, "\(contrast(palette.quiet, on: ground))") }
        }
    }

    private func contrast(_ ink: Color, on ground: Color) -> Double {
        let top = ink.resolve(in: EnvironmentValues()), under = ground.resolve(in: EnvironmentValues())
        func light(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        let a = light(Double(top.red * top.opacity + under.red * (1 - top.opacity))) + 0.05, b = light(Double(under.red)) + 0.05
        return max(a, b) / min(a, b)
    }
}
