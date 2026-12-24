import Foundation
import Observation

struct GardenContent: Hashable, Sendable {
    /// Oldest first, today last.
    var strip: [Stretch]
    var today: Day
    var streak: Int
    /// The one project the garden is narrowed to, or `nil` for all of them.
    var only: Project?
    var projects: [Project]
}

/// The strip of days. It can be narrowed to one project.
@MainActor
@Observable
final class GardenViewModel {
    private(set) var state = LoadState<GardenContent>.loading
    /// The projects there are to narrow it to, known even when the one chosen has nothing in it.
    private(set) var projects: [Project] = []
    private(set) var only: Project.ID?

    let time: any TimeSource
    private let repository: any GardenRepository

    init(repository: any GardenRepository, time: any TimeSource) {
        self.repository = repository
        self.time = time
    }

    var onlyProject: Project? { projects.first { $0.id == only } }

    func observe() async {
        let changes = await repository.changes()
        await load()
        for await _ in changes { await load() }
    }

    func load() async {
        do {
            let garden = try await repository.garden()
            projects = garden.projects
            if onlyProject == nil { only = nil }
            let ledger = Ledger(sessions: garden.sessions, timeZone: time.timeZone), today = ledger.day(of: time.now)
            let strip = Stretch.strip(ledger, projects: garden.projects, only: only, today: today)
            state = strip.isEmpty ? .empty : .loaded(GardenContent(strip: strip, today: today, streak: ledger.streak(today: today),
                                                                   only: onlyProject, projects: garden.projects))
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    func show(only project: Project.ID?) async {
        only = project
        await load()
    }
}
