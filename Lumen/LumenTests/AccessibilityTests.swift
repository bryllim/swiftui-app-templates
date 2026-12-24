import SwiftUI
import Testing
import UIKit
@testable import Lumen

/// Reads the tree VoiceOver would, because what is hidden from it and how big its
/// targets are cannot be seen on screen.
@MainActor
@Suite(.serialized)
struct AccessibilityTests {
    private func open(_ arrange: (Router) -> Void) async throws -> Hosted {
        let habits = ["Read", "Run", "Walk"].map { Stage.habit($0) }
        let app = AppEnvironment(repository: Stage.repository(habits), time: Stage.time)
        arrange(app.router)
        if app.router.detail != nil { app.router.detail = habits[0].id }
        await app.home.load()
        await app.year.load()
        await app.settings.load()
        let hosted = try Hosted(RootView(app: app))
        _ = await eventually { !hosted.elements.isEmpty }
        // The stage finishes turning into a list, and a sheet finishes rising, a moment after they appear.
        try await Task.sleep(for: .milliseconds(700))
        return hosted
    }

    @Test(arguments: AppTab.allCases)
    func navigationIsBigEnoughToTouch(tab: AppTab) async throws {
        let screen = try await open { $0.tab = tab }
        defer { screen.close() }
        for name in AppTab.allCases.map(\.title) {
            let mark = try #require(screen.button(name), "\(name) in \(screen.labels)")
            #expect(mark.frame.width >= 44 && mark.frame.height >= 44, "\(name) is \(mark.frame.size)")
        }
    }

    @Test func theDiscIsOneButtonAndGivesWayToTheList() async throws {
        let paged = try await open { _ in }
        #expect(paged.labels.count { $0.contains("Read") } == 1, "\(paged.labels)")
        #expect(!paged.labels.contains { $0.contains("Walk") }, "the list is covered by the stage")
        paged.close()

        let listed = try await open { $0.isHomeList = true }
        defer { listed.close() }
        for name in ["Read", "Run", "Walk"] {
            let rows = listed.elements.filter { $0.label.contains(name) }
            #expect(rows.count == 1, "\(name) in \(listed.labels)")
            #expect(rows.allSatisfy { $0.frame.height < 200 }, "the big disc is still there")
        }
    }

    @Test func theYearCanBeNarrowedToOneHabit() async throws {
        let year = try await open { $0.tab = .year }
        defer { year.close() }
        for name in ["All", "Read", "Run", "Walk"] {
            let choice = try #require(year.button(name), "\(name) in \(year.labels)")
            #expect(choice.frame.height >= 44)
            #expect(choice.traits.contains(.selected) == (name == "All"))
        }
        #expect(!year.labels.contains("Habit shown"), "the strip has swallowed its own buttons")
        try await year.press("Run")
        #expect(await eventually { year.button("Run")?.traits.contains(.selected) == true })
    }

    /// Everything that scrolls, with something inside it that must be reachable.
    enum Scrolling: String, CaseIterable, Sendable {
        case list, settings, detail, form, day, arrange

        var landmark: String {
            switch self {
            case .list: "Walk"
            case .settings: "Reorder habits"
            case .detail: "Mark this day as done"
            case .form: "Every day"
            case .day, .arrange: "Run"
            }
        }
    }

    @Test(arguments: Scrolling.allCases)
    func whatScrollsStillShowsWhatIsInside(screen: Scrolling) async throws {
        let shown = try await open { router in
            switch screen {
            case .list: router.isHomeList = true
            case .settings: router.tab = .settings
            case .detail: router.detail = UUID()
            case .form: router.sheet = .create
            case .day: router.sheet = .day(Stage.today - 1)
            case .arrange: router.sheet = .arrange
            }
        }
        defer { shown.close() }
        #expect(await eventually { shown.labels.contains { $0.contains(screen.landmark) } }, "\(shown.labels)")
        #expect(shown.elements.allSatisfy { !$0.label.isEmpty }, "something has no name: \(shown.labels)")
    }
}
