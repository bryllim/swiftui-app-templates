import SkyEngine
import SwiftUI
import Testing
@testable import Cirrus

extension OnScreen {
    /// Every screen in every state, in a real window and read the way VoiceOver reads it.
    @MainActor
    @Suite(.serialized)
    struct ScreenTests {
        private static let noon = FixedTime(now: Date(timeIntervalSince1970: 1_798_200_000))

        private func open(_ screen: StagedScreen, _ state: StagedState = .loaded, writes: Bool = true, size: CGSize = CGSize(width: 393, height: 852), type: DynamicTypeSize = .large) throws -> (AppEnvironment, Hosted) {
            let app = LaunchOptions.stage(state, screen: screen, time: Self.noon, failsWriting: !writes, plates: PlateStore(folder: nil))
            LaunchOptions.route(app, to: screen, query: "")
            return (app, try Hosted(RootView(app: app).environment(\.dynamicTypeSize, type), size: size))
        }

        @Test(arguments: [StagedScreen.home, .places, .search, .settings], [StagedState.loaded, .loading, .empty, .error, .damaged])
        func everyStateSaysWhatItIsAndCanBePressed(_ name: StagedScreen, _ state: StagedState) async throws {
            for (size, type) in [(CGSize(width: 393, height: 852), DynamicTypeSize.large), (CGSize(width: 375, height: 667), .accessibility5)] {
                let (_, screen) = try open(name, state, size: size, type: type)
                defer { screen.close() }
                let expected: String = switch (name, state) {
                case (.home, .loaded): "Time"
                case (.home, .loading): "Fetching the weather"
                case (.home, .empty): "No places yet"
                case (.home, .error): "The weather did not arrive"
                case (.places, .loading): "Fetching your places"
                case (.places, .empty): "No places yet"
                case (.places, .loaded): "Arrange"
                case (.search, .loading): "Fetching the cities"
                case (.search, .error): "The list of cities would not open"
                case (.settings, .loading): "Fetching your settings"
                case (.settings, .loaded): "This is sample weather"
                case (.settings, .empty): "Add a place"
                case (.search, .loaded), (.search, .empty): "Abu Dhabi, United Arab Emirates"
                default: "Your places would not open"
                }
                #expect(await eventually { screen.element(expected) != nil }, "\(name) \(state) \(type): \(screen.labels)")
                if state == .error { #expect(screen.button("Try again") != nil) }
                for element in screen.elements where element.isButton {
                    #expect(!element.label.isEmpty, "a button without a name on \(name) \(state)")
                    #expect(element.frame.width >= 43.5 && element.frame.height >= 35.5, "\(element.label) is \(element.frame.size) on \(name) \(state)")
                }
            }
        }

        @Test func homeSaysTheWeatherIsInventedAndLeadsToTheRest() async throws {
            let (app, screen) = try open(.home)
            defer { screen.close() }
            #expect(await eventually { screen.element("Sample weather") != nil })
            #expect(screen.button("Settings") != nil && screen.button("More detail") != nil)
            try await screen.press("Places")
            #expect(app.router.showsPlaces)
            #expect(await eventually { screen.element("Time") == nil }, "home is covered, so it is not read")
            try await screen.press("Close")
            #expect(await eventually { screen.element("Time") != nil })
        }

        @Test func timeCanBeMovedWithoutDragging() async throws {
            let (app, screen) = try open(.home)
            defer { screen.close() }
            #expect(await eventually { screen.element("Time") != nil })
            screen.element("Time")?.object.accessibilityIncrement()
            #expect(app.home.shown > app.home.now)
            try await screen.perform("Next day") { $0 == "Time" }
            #expect(app.home.shown > app.home.now.addingTimeInterval(86_400))
            try await screen.perform("Back to now") { $0 == "Time" }
            #expect(app.home.isNow)
        }

        @Test func aFailedHomeRecoversWhenAskedAgain() async throws {
            let (app, screen) = try open(.home, .error)
            defer { screen.close() }
            #expect(await eventually { screen.button("Try again") != nil })
            try await Task.sleep(for: .seconds(4))
            try await screen.press("Try again")
            #expect(await eventually { app.home.state.value != nil })
        }

        @Test func placesCanBeMovedAndRemovedWithoutGestures() async throws {
            let (app, screen) = try open(.places)
            defer { screen.close() }
            try await screen.perform("Move down") { $0.hasPrefix("Lisbon") }
            #expect(await eventually { app.places.rows.first?.id == "singapore" })
            #expect(await eventually { screen.labels.first { $0.hasPrefix("Singapore") } != nil })
            try await screen.perform("Remove") { $0.hasPrefix("Lisbon") }
            #expect(await eventually { screen.button("Undo") != nil }, "\(screen.labels)")
            let undo = try #require(screen.button("Undo")), add = try #require(screen.button("Add a place"))
            #expect(undo.frame.maxY <= add.frame.minY + 1 && undo.frame.minY > 0, "it is in sight and not under the button")
            try await screen.press("Undo")
            #expect(await eventually { app.places.rows.map(\.id).prefix(2) == ["singapore", "lisbon"] })
            #expect(try await app.repository.atlas().places.prefix(2).map(\.id) == ["singapore", "lisbon"])
        }

        @Test func undoStaysInSightWhenSomethingElseFails() async throws {
            let (app, screen) = try open(.undo, size: CGSize(width: 375, height: 667), type: .accessibility5)
            defer { screen.close() }
            #expect(await eventually { screen.button("Undo") != nil }, "\(screen.labels)")
            #expect(app.places.removed != nil)
            #expect(try #require(screen.button("Undo")).frame.maxY <= 667)
        }

        @Test func aChangeThatCannotBeKeptIsSaid() async throws {
            let (app, screen) = try open(.places, writes: false)
            defer { screen.close() }
            try await screen.perform("Remove") { $0.hasPrefix("Lisbon") }
            #expect(await eventually { screen.labels.contains { $0.contains("could not be saved") } })
            #expect(app.places.rows.count == 5)
        }

        @Test func openingAPlaceGoesHomeToIt() async throws {
            let (app, screen) = try open(.places)
            defer { screen.close() }
            #expect(await eventually { screen.elements.contains { $0.label.hasPrefix("Cape Town") } })
            let row = try #require(screen.elements.first { $0.label.hasPrefix("Cape Town") })
            #expect(row.object.accessibilityActivate())
            #expect(await eventually { !app.router.showsPlaces && app.home.state.value?.place.id == "cape-town" })
        }

        @Test func choosingACityAddsItAndOpensItsSky() async throws {
            let (app, screen) = try open(.search)
            defer { screen.close() }
            #expect(await eventually { app.search.state.value != nil })
            app.search.query = "tokyo"
            try await screen.press("Tokyo, Japan")
            #expect(await eventually { app.router.sheet == nil && !app.router.showsPlaces && app.home.state.value?.place.id == "tokyo" })
            #expect(app.search.query.isEmpty)
            app.search.query = "atlantis"
            #expect(app.search.state == .empty)
        }

        @Test func aSearchThatFindsNothingHasAWayOn() async throws {
            let (app, screen) = try open(.search)
            defer { screen.close() }
            #expect(await eventually { app.search.state.value != nil })
            app.search.query = "atlantis"
            #expect(await eventually { screen.element("No city by that name") != nil })
            try await screen.press("Show them all")
            #expect(app.search.state.value?.isEmpty == false)
        }

        @Test func aUnitChosenShowsOnHome() async throws {
            let (app, screen) = try open(.settings)
            defer { screen.close() }
            let before = app.home.units.temperature
            try await screen.press(before == .celsius ? "Fahrenheit" : "Celsius")
            #expect(await eventually { app.home.units.temperature != before })
        }
    }
}
