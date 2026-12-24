import SwiftUI
import Testing
@testable import Basalt

/// What a slow load looks like, and that a quick one looks like nothing at all.
@MainActor
@Suite(.serialized)
struct LoadingTests {
    enum Screen: String, CaseIterable, Sendable {
        case home, garden, patterns, projects, settings, session, note, edit, create, filter

        /// Something only the loaded screen has.
        var landmark: String {
            switch self {
            case .home: "Start"
            case .garden: "at 9:00"
            case .patterns: "Best day"
            case .projects: "Admin"
            case .settings: "When time is up"
            case .session: "Delete session"
            case .note: "Note"
            case .edit: "Archive project"
            case .create: "Daily aim"
            case .filter: "Admin"
            }
        }

        /// Screens that know enough beforehand to be the right height at once.
        static let predictable: [(Screen, DynamicTypeSize)] = [Screen.settings, .create, .edit].flatMap { [($0, .large), ($0, .accessibility5)] }
    }

    private let repository: LateRepository
    private let app: AppEnvironment
    private let session = Stage.session()

    init() {
        repository = LateRepository(Stage.garden([session]))
        app = AppEnvironment(repository: repository, time: Stage.time)
    }

    private func open(_ screen: Screen, size: DynamicTypeSize = .large) throws -> Hosted {
        switch screen {
        case .home, .garden, .patterns, .projects, .settings: app.router.place = Place(rawValue: screen.rawValue) ?? .home
        case .session: app.router.sheet = .session(session.id)
        case .note: app.router.sheet = .note(session.id)
        case .edit: app.router.sheet = .project(.edit(Stage.thesis.id))
        case .create: app.router.sheet = .project(.create)
        case .filter: (app.router.place, app.router.sheet) = (.garden, .gardenFilter)
        }
        return try Hosted(RootView(app: app).environment(\.dynamicTypeSize, size))
    }

    private func shows(_ hosted: Hosted, _ words: String) -> Bool { hosted.labels.contains { $0.contains(words) } }

    // The name of the note sheet is there before the note is, so it is not a sign of having loaded.
    @Test(arguments: Screen.allCases.filter { $0 != .note })
    func aSlowLoadIsAnnouncedOnceAndGivesWay(screen: Screen) async throws {
        await repository.hold()
        let hosted = try open(screen)
        defer { hosted.close() }
        #expect(!shows(hosted, "Loading"), "the outline was there from the first moment")
        #expect(await eventually { hosted.labels.count { $0 == "Loading" } == 1 }, "\(hosted.labels)")
        #expect(!shows(hosted, screen.landmark), "\(hosted.labels)")

        await repository.answer()
        #expect(await eventually { shows(hosted, screen.landmark) && !shows(hosted, "Loading") }, "\(hosted.labels)")
    }

    @Test(arguments: Screen.allCases)
    func aQuickLoadNeverShowsAnOutline(screen: Screen) async throws {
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
        await repository.hold()
        let hosted = try open(screen, size: size)
        defer { hosted.close() }
        #expect(await eventually { shows(hosted, "Loading") })
        try await Task.sleep(for: .seconds(1.2))
        let before = hosted.scrollHeights

        await repository.answer()
        #expect(await eventually { !shows(hosted, "Loading") })
        try await Task.sleep(for: .seconds(1.2))
        let after = hosted.scrollHeights
        #expect(!before.isEmpty)
        #expect(before.count == after.count && zip(before, after).allSatisfy { abs($0 - $1) <= 2 }, "\(before) became \(after)")
    }

    @Test func theLightComesInFromOneSideAndLeavesByTheOther() {
        let places = stride(from: 0, to: PassingLight.crossing, by: 0.1).map { PassingLight.place(at: 1_000 * PassingLight.period + $0) }
        #expect(places == places.sorted())
        #expect((places.first ?? 0) <= -0.7 && (places.last ?? 0) >= 1.65)
        #expect((0.3...0.7).contains(PassingLight.still), "with motion reduced it has to stay where it can be seen")
    }
}
