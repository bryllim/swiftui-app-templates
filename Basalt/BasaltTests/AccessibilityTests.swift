import SwiftUI
import Testing
import UIKit
@testable import Basalt

/// Reads the tree VoiceOver would, because what is hidden from it and how big its targets are cannot be seen on screen.
@MainActor
@Suite(.serialized)
struct AccessibilityTests {
    private func open(_ garden: Garden? = nil, size: DynamicTypeSize = .large, _ arrange: (AppEnvironment) -> Void = { _ in }) async throws -> Hosted {
        let app = AppEnvironment(repository: MockGardenRepository(garden ?? Stage.garden([Stage.session(daysAgo: 1), Stage.session()])), time: Stage.time)
        arrange(app)
        let hosted = try Hosted(RootView(app: app).environment(\.dynamicTypeSize, size))
        _ = await eventually { !hosted.elements.isEmpty }
        // A sheet finishes rising, and a page finishes coming in, a moment after they appear.
        try await Task.sleep(for: .milliseconds(1_100))
        return hosted
    }

    @Test(arguments: Place.allCases)
    func everythingHasANameAndButtonsAreBigEnough(place: Place) async throws {
        let screen = try await open { $0.router.place = place }
        defer { screen.close() }
        #expect(screen.elements.allSatisfy { !$0.label.isEmpty }, "\(screen.labels)")
        for button in screen.elements where button.isButton {
            #expect(button.frame.width >= 43.9 && button.frame.height >= 43.9, "\(button.label) is \(button.frame.size)")
        }
        for name in ["Garden", "Patterns"] { #expect(screen.button(name) != nil, "\(name) in \(screen.labels)") }
    }

    @Test func theStoneSetsTheLengthAndSaysIt() async throws {
        let home = try await open()
        defer { home.close() }
        let stone = try #require(home.element("Length"), "\(home.labels)")
        #expect(stone.traits.contains(.adjustable))
        #expect(stone.object.accessibilityValue == "25 minutes")
        stone.object.accessibilityIncrement()
        #expect(await eventually { home.element("Length")?.object.accessibilityValue != "25 minutes" })
    }

    @Test func aRunningSessionShowsNoBarAndCanBeEndedWithoutHolding() async throws {
        var garden = Stage.garden()
        garden.running = Running(kind: .focus(Stage.thesis.id), planned: 1_500, startedAt: Stage.now - 300)
        let running = try await open(garden)
        defer { running.close() }
        #expect(running.button("Garden") == nil && running.button("Patterns") == nil && running.button("Settings") == nil)
        let stone = try #require(running.button("Thesis"), "\(running.labels)")
        #expect(stone.object.accessibilityValue?.contains("20 minutes") == true)
        #expect(stone.object.accessibilityCustomActions?.contains { $0.name == "End early" } == true)
    }

    @Test func everyStoneInTheGardenCanBeOpenedAndDeletedAndPutBack() async throws {
        let garden = try await open { $0.router.place = .garden }
        defer { garden.close() }
        let stones = garden.elements.filter { $0.label.hasPrefix("Thesis, 25 minutes") }
        #expect(stones.count == 2, "\(garden.labels)")
        #expect(stones.last?.object.accessibilityActivate() == true)
        try await garden.press("Delete session")
        try #require(await eventually { garden.button("Undo") != nil })
        let undo = try #require(garden.button("Undo")).frame.size
        #expect(undo.width >= 43.9 && undo.height >= 43.9, "Undo is \(undo)")
        try await garden.press("Undo")
        #expect(await eventually { garden.elements.count { $0.label.hasPrefix("Thesis, 25 minutes") } == 2 }, "\(garden.labels)")
    }

    @Test func aSheetHidesWhatIsBehindIt() async throws {
        let sheet = try await open { ($0.router.place, $0.router.sheet) = (.projects, .project(.create)) }
        defer { sheet.close() }
        #expect(sheet.element("Projects") == nil, "\(sheet.labels)")
        #expect(sheet.button("Garden") == nil)
        for stone in Pebble.allCases { #expect(sheet.button(stone.name) != nil, "\(stone.name) in \(sheet.labels)") }
        try await sheet.press("Add")
        #expect(await eventually { sheet.labels.contains("It needs a name.") }, "\(sheet.labels)")
    }

    @Test func thePatternIsOneAdjustableThing() async throws {
        let patterns = try await open { $0.router.place = .patterns }
        defer { patterns.close() }
        let field = try #require(patterns.element("Focus by hour"), "\(patterns.labels)")
        #expect(field.traits.contains(.adjustable))
        field.object.accessibilityIncrement()
        #expect(await eventually { patterns.element("Focus by hour")?.object.accessibilityValue?.hasPrefix("10") == true })
    }

    /// Nothing may drop out when the text is as large as it gets.
    @Test(arguments: Place.allCases)
    func theLargestTextKeepsEverything(place: Place) async throws {
        let usual = try await open { $0.router.place = place }
        let labels = usual.labels
        usual.close()
        let large = try await open(size: .accessibility5) { $0.router.place = place }
        defer { large.close() }
        #expect(Set(labels).subtracting(large.labels).isEmpty)
    }

    @Test(arguments: [Place.home, .garden, .patterns, .projects])
    func anEmptyPlaceOffersOneWayForward(place: Place) async throws {
        let empty = try await open(Garden()) { $0.router.place = place }
        defer { empty.close() }
        let ways = ["Add a project", "Start a session", "New project"]
        #expect(empty.elements.count { $0.isButton && ways.contains($0.label) } == 1, "\(empty.labels)")
    }
}
