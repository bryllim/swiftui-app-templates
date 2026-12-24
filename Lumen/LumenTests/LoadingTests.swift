import SwiftUI
import Testing
@testable import Lumen

/// What a slow load looks like, and that a quick one looks like nothing at all.
@MainActor
@Suite(.serialized)
struct LoadingTests {
    enum Screen: String, CaseIterable, Sendable {
        case today, list, year, settings, detail, create, edit, day, arrange

        /// Something only the loaded screen has.
        var landmark: String {
            switch self {
            case .today, .list: "Read"
            case .year: "All"
            case .settings: "Reorder habits"
            case .detail: "See its whole year"
            case .create, .edit: "Every day"
            case .day, .arrange: "Water the balcony tomatoes"
            }
        }

        /// Screens that know enough to be the right height at once. At the largest text sizes a day
        /// is not one of them: "Done at 7:10 am" takes two lines there and "Not done" takes one.
        static let predictable: [(Screen, DynamicTypeSize)] = [Screen.settings, .create, .edit, .arrange]
            .flatMap { [($0, .large), ($0, .accessibility5)] } + [(.day, .large)]
    }

    private let repository: LateRepository
    private let app: AppEnvironment
    private let habits = [
        Stage.habit("Read"),
        Stage.habit("Water the balcony tomatoes", .weekdays([.monday, .sunday]), goal: Goal(amount: 8, unit: "glasses"))
    ]

    init() {
        repository = LateRepository(Stage.repository(habits))
        app = AppEnvironment(repository: repository, time: Stage.time)
    }

    private func open(_ screen: Screen, size: DynamicTypeSize = .large) throws -> Hosted {
        switch screen {
        case .today: break
        case .list: app.router.isHomeList = true
        case .year: app.router.tab = .year
        case .settings: app.router.tab = .settings
        case .detail: app.router.detail = habits[1].id
        case .create: app.router.sheet = .create
        case .edit: app.router.sheet = .edit(habits[1].id)
        case .day: app.router.sheet = .day(Stage.today - 1)
        case .arrange: app.router.sheet = .arrange
        }
        return try Hosted(RootView(app: app).environment(\.dynamicTypeSize, size))
    }

    private func shows(_ hosted: Hosted, _ words: String) -> Bool { hosted.labels.contains { $0.contains(words) } }

    @Test(arguments: Screen.allCases)
    func aSlowLoadIsAnnouncedOnceAndGivesWay(screen: Screen) async throws {
        await repository.hold()
        let hosted = try open(screen)
        defer { hosted.close() }
        #expect(!shows(hosted, "Loading"), "the skeleton was there from the first moment")
        #expect(await eventually { hosted.labels.count { $0 == "Loading" } == 1 }, "\(hosted.labels)")
        #expect(!shows(hosted, screen.landmark))

        await repository.answer()
        #expect(await eventually { shows(hosted, screen.landmark) && !shows(hosted, "Loading") }, "\(hosted.labels)")
    }

    @Test(arguments: Screen.allCases)
    func aQuickLoadNeverShowsASkeleton(screen: Screen) async throws {
        let hosted = try open(screen)
        defer { hosted.close() }
        let end = ContinuousClock.now + LoadingStage<EmptyView, EmptyView>.patience * 3
        while ContinuousClock.now < end {
            #expect(!shows(hosted, "Loading"))
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(shows(hosted, screen.landmark), "\(hosted.labels)")
    }

    @Test(arguments: Screen.predictable)
    func nothingMovesWhenTheContentArrives(screen: Screen, size: DynamicTypeSize) async throws {
        await app.home.load()
        await repository.hold()
        let hosted = try open(screen, size: size)
        defer { hosted.close() }
        #expect(await eventually { shows(hosted, "Loading") })
        try await Task.sleep(for: .seconds(Motion.settleDuration * 2))
        let before = hosted.scrollHeights

        await repository.answer()
        #expect(await eventually { !shows(hosted, "Loading") })
        try await Task.sleep(for: .seconds(Motion.settleDuration * 2))
        let after = hosted.scrollHeights
        #expect(!before.isEmpty)
        #expect(before.count == after.count && zip(before, after).allSatisfy { abs($0 - $1) <= 2 }, "\(before) became \(after)")
    }

    @Test func theLightComesInFromOneSideAndLeavesByTheOther() {
        let places = stride(from: 0, to: PassingLight.crossing, by: 0.1).map { PassingLight.place(at: 1_000 * PassingLight.period + $0) }
        #expect(places == places.sorted())
        #expect((places.first ?? 0) <= -0.7 && (places.last ?? 0) >= 1.65)
        #expect(PassingLight.place(at: PassingLight.period - 0.1) == PassingLight.place(at: PassingLight.crossing), "it rests out of sight")
        #expect((0.3...0.7).contains(PassingLight.still), "with motion reduced it has to stay where it can be seen")
    }
}
