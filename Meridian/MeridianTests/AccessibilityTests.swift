import SwiftUI
import Testing
import UIKit
@testable import Meridian

/// Every screen and sheet in a real window, read the way VoiceOver reads it.
@MainActor
enum Shown {
    enum Screen: String, CaseIterable, Sendable {
        case now, plan, pack, trips, tripNew, tripEdit, item, stay, itemNew, itemEdit, papers, thing, thingNew, bag, money, expense, expenseNew, convert, settings

        var tab: AppTab {
            switch self {
            case .plan, .item, .stay, .itemNew, .itemEdit: .plan
            case .pack, .thing, .thingNew, .bag: .pack
            default: .now
            }
        }

        var sheets: [Sheet] {
            switch self {
            case .now, .plan, .pack: []
            case .trips: [.trips]
            case .tripNew: [.tripForm(nil)]
            case .tripEdit: [.tripForm(SampleTrips.japanID)]
            case .item: [.item(SampleTrips.flightID)]
            case .stay: [.item(SampleTrips.stayID)]
            case .itemNew: [.itemForm(nil, on: nil)]
            case .itemEdit: [.itemForm(SampleTrips.flightID, on: nil)]
            case .papers: [.papers]
            case .thing: [.thing(SampleTrips.thingID, bag: nil)]
            case .thingNew: [.thing(nil, bag: nil)]
            case .bag: [.bag(SampleTrips.bagID)]
            case .money: [.money]
            case .expense: [.expense(SampleTrips.expenseID)]
            case .expenseNew: [.expense(nil)]
            case .convert: [.converter]
            case .settings: [.settings]
            }
        }

        /// The trip that has something to show here.
        var trip: Trip.ID? { self == .money || self == .expense ? SampleTrips.lisbonID : nil }

        /// Something only the loaded screen has.
        var landmark: String {
            switch self {
            case .now: "days to go"
            case .plan: "Flight to Tokyo"
            case .pack: "8 of 18 packed"
            case .trips: "Patagonia"
            case .tripNew: "First day"
            case .tripEdit: "First day"
            case .item: "Heathrow"
            case .stay: "Kanda"
            case .itemNew, .itemEdit: "Set off before"
            case .papers: "Rail pass voucher"
            case .thing, .thingNew: "How many"
            case .bag: "Remove this bag"
            case .money: "spent in Lisbon"
            case .expense, .expenseNew: "Currency"
            case .convert: "sample"
            case .settings: "Kilometres"
            }
        }
    }

    static func open(_ screen: Screen, _ repository: any TripRepository, time: any TimeSource = Stage.time, size: DynamicTypeSize = .large, width: CGFloat = 393) throws -> (AppEnvironment, Hosted) {
        let app = AppEnvironment(repository: repository, time: time)
        app.root.tab = screen.tab
        app.desk.chosen = screen.trip
        screen.sheets.forEach(app.root.show)
        return (app, try Hosted(RootView(app: app).environment(\.dynamicTypeSize, size), size: CGSize(width: width, height: 852)))
    }
}

@MainActor
@Suite(.serialized)
struct AccessibilityTests {
    typealias Screen = Shown.Screen

    func shows(_ hosted: Hosted, _ words: String) -> Bool { hosted.elements.contains { $0.label.localizedCaseInsensitiveContains(words) || $0.value.localizedCaseInsensitiveContains(words) } }

    @Test(arguments: Screen.allCases)
    func everythingHasANameAndCanBeTouched(screen: Screen) async throws {
        let (_, hosted) = try Shown.open(screen, MockTripRepository(Stage.samples))
        defer { hosted.close() }
        #expect(await eventually { shows(hosted, screen.landmark) }, "\(hosted.labels)")
        try await Task.sleep(for: .milliseconds(700))
        for element in hosted.elements {
            #expect(!element.label.isEmpty, "something has no name at \(element.frame) in \(hosted.labels)")
            guard element.isButton else { continue }
            #expect(element.frame.width >= 43.5 && element.frame.height >= 43.5, "\(element.label) is \(element.frame.size)")
        }
    }

    @Test(arguments: Screen.allCases)
    func aSlowLoadIsAnnouncedOnceAndGivesWay(screen: Screen) async throws {
        let repository = LateRepository(MockTripRepository(Stage.samples))
        await repository.hold()
        let start = ContinuousClock.now
        let (_, hosted) = try Shown.open(screen, repository)
        defer { hosted.close() }
        let isEarly = !hosted.labels.contains("Loading")
        // Opening the very first window can itself take longer than the placeholders wait.
        if ContinuousClock.now - start < .milliseconds(250) { #expect(isEarly, "the placeholders were there from the first moment") }
        #expect(await eventually { hosted.labels.count { $0 == "Loading" } == 1 }, "\(hosted.labels)")
        #expect(!shows(hosted, screen.landmark))
        await repository.answer()
        #expect(await eventually { shows(hosted, screen.landmark) && !hosted.labels.contains("Loading") }, "\(hosted.labels)")
    }

    @Test(arguments: Screen.allCases)
    func everyErrorCanBeTriedAgain(screen: Screen) async throws {
        let (_, hosted) = try Shown.open(screen, MockTripRepository(Stage.samples, behaviour: .failingUntil(Date() + 1.5)))
        defer { hosted.close() }
        #expect(await eventually { hosted.button("Try again") != nil }, "\(hosted.labels)")
        #expect(shows(hosted, "Nothing in them has been changed"))
        try await Task.sleep(for: .seconds(1.6))
        try await hosted.press("Try again")
        #expect(await eventually { shows(hosted, screen.landmark) }, "\(hosted.labels)")
    }

    @Test func readinessIsSaidInFull() async throws {
        let (_, hosted) = try Shown.open(.now, MockTripRepository(Stage.samples))
        defer { hosted.close() }
        #expect(await eventually { hosted.button("12 of 13 booked") != nil }, "\(hosted.labels)")
        #expect(hosted.button("3 of 4 papers ready") != nil && hosted.button("8 of 18 packed") != nil)
    }

    @Test(arguments: AppTab.allCases)
    func theDialIsThreeButtonsWithOneChosen(tab: AppTab) async throws {
        let screen: Screen = switch tab { case .now: .now; case .plan: .plan; case .pack: .pack }
        let (app, hosted) = try Shown.open(screen, MockTripRepository(Stage.samples))
        defer { hosted.close() }
        #expect(await eventually { shows(hosted, screen.landmark) })
        for name in AppTab.allCases {
            let mark = try #require(hosted.button(name.title), "\(hosted.labels)")
            #expect(mark.traits.contains(.selected) == (name == tab))
        }
        try await hosted.press("Pack")
        #expect(app.root.tab == .pack)
    }

    @Test func aSheetHidesWhatIsUnderIt() async throws {
        let (_, hosted) = try Shown.open(.settings, MockTripRepository(Stage.samples))
        defer { hosted.close() }
        #expect(await eventually { shows(hosted, "Kilometres") })
        #expect(!shows(hosted, "days to go") && hosted.button("Pack") == nil, "\(hosted.labels)")
        try await hosted.press("Close")
        #expect(await eventually { shows(hosted, "days to go") }, "\(hosted.labels)")
    }

    // MARK: The day ruler

    /// The page is moved by a scroll view asked to go to a heading, which has failed silently before.
    @Test(arguments: [3, 4, 7])
    func aDayOnTheRulerScrollsThePageToIt(index: Int) async throws {
        let (app, hosted) = try Shown.open(.plan, MockTripRepository(Stage.samples))
        defer { hosted.close() }
        #expect(await eventually { shows(hosted, "Flight to Tokyo") && !hosted.pages.isEmpty })
        let content = try #require(app.plan.state.value), day = content.days[index], page = try #require(hosted.pages.first), before = page.contentOffset.y
        try await hosted.press(day.spoken)
        let top = try #require(content.top(of: day.day)), end = page.contentSize.height - page.bounds.height + page.adjustedContentInset.bottom
        #expect(await eventually { page.contentOffset.y > before + 100 }, "the page did not move from \(before)")
        try await Task.sleep(for: .milliseconds(900))
        let goal = min(top - page.adjustedContentInset.top, end)
        #expect(abs(page.contentOffset.y - goal) < 60, "at \(page.contentOffset.y), wanted \(goal)")
        #expect(await eventually { hosted.button(day.spoken)?.traits.contains(.selected) == true }, "the ruler did not follow")
    }

    // MARK: Clear of the dial

    /// The dial floats over the foot of the page, so the page has to scroll far enough to clear it.
    @Test(arguments: [Screen.now, .plan, .pack], [DynamicTypeSize.large, .accessibility5])
    func theLastRowScrollsClearOfTheDial(screen: Screen, size: DynamicTypeSize) async throws {
        let (_, hosted) = try Shown.open(screen, MockTripRepository(Stage.samples), size: size, width: 375)
        defer { hosted.close() }
        #expect(await eventually { shows(hosted, screen.landmark) })
        #expect(await eventually { !hosted.pages.isEmpty })
        try await Task.sleep(for: .milliseconds(400))
        let page = try #require(hosted.pages.first), dial = try #require(hosted.button("Plan"))
        page.setContentOffset(CGPoint(x: 0, y: page.contentSize.height - page.bounds.height + page.adjustedContentInset.bottom), animated: false)
        try await Task.sleep(for: .milliseconds(400))
        let tabs = Set(AppTab.allCases.map(\.title))
        let last = try #require(hosted.elements.filter { !tabs.contains($0.label) }.map(\.frame.maxY).max())
        #expect(last <= dial.frame.minY + 1, "the last row ends at \(last) and the dial starts at \(dial.frame.minY)")
    }

    // MARK: Large text

    /// Nothing may be wider than the narrowest phone at the largest text size.
    @Test(arguments: Screen.allCases)
    func theLargestTextStaysOnTheScreen(screen: Screen) async throws {
        let (_, hosted) = try Shown.open(screen, MockTripRepository(Stage.samples), size: .accessibility5, width: 375)
        defer { hosted.close() }
        #expect(await eventually { shows(hosted, screen.landmark) }, "\(hosted.labels)")
        try await Task.sleep(for: .milliseconds(500))
        for page in hosted.pages { #expect(page.contentSize.width <= page.bounds.width + 0.5) }
        // What lies in a strip that scrolls sideways may be off to one side.
        let strips = hosted.strips
        for element in hosted.elements where element.isButton && !strips.contains(where: { $0.minY <= element.frame.midY && element.frame.midY <= $0.maxY }) { #expect(element.frame.minX >= -1 && element.frame.maxX <= 376, "\(element.label) at \(element.frame)") }
    }

    /// The first row of the form is its title, and the row for the place comes right under it.
    @Test func whatIsTypedStandsInTheMiddleOfItsRow() async throws {
        let (_, hosted) = try Shown.open(.itemNew, MockTripRepository(Stage.samples))
        defer { hosted.close() }
        #expect(await eventually { hosted.button("Where") != nil })
        try await Task.sleep(for: .milliseconds(700))
        let field = try #require(hosted.elements.first { $0.label == "Title" }), below = try #require(hosted.button("Where"))
        #expect(abs(field.frame.midY - (below.frame.minY - below.frame.height / 2)) < 3, "\(field.frame) over \(below.frame)")
    }

    /// What is typed has to stand on the same line as the word for it.
    @Test(arguments: [DynamicTypeSize.large, .xxxLarge])
    func fieldsAreTallEnoughForTheirText(size: DynamicTypeSize) async throws {
        let (_, hosted) = try Shown.open(.itemEdit, MockTripRepository(Stage.samples), size: size)
        defer { hosted.close() }
        #expect(await eventually { !hosted.fields.isEmpty })
        for (field, frame) in hosted.fields { #expect(frame.height >= (field.font?.lineHeight ?? 0) - 1, "\(field.text ?? "") has \(frame.height)") }
    }
}
