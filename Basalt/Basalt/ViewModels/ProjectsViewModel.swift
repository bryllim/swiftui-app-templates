import Foundation
import Observation

struct ProjectsContent: Hashable, Sendable {
    var open: [ProjectLine]
    var archived: [Project]
}

/// The short list of what there is to work on, and what has been put away.
@MainActor
@Observable
final class ProjectsViewModel {
    private(set) var state = LoadState<ProjectsContent>.loading

    private let repository: any GardenRepository
    private let time: any TimeSource
    private let notices: NoticeViewModel

    init(repository: any GardenRepository, time: any TimeSource, notices: NoticeViewModel) {
        self.repository = repository
        self.time = time
        self.notices = notices
    }

    func observe() async {
        let changes = await repository.changes()
        await load()
        for await _ in changes { await load() }
    }

    func load() async {
        do {
            let garden = try await repository.garden()
            let ledger = Ledger(sessions: garden.sessions, timeZone: time.timeZone), today = ledger.day(of: time.now)
            state = garden.projects.isEmpty ? .empty : .loaded(ProjectsContent(
                open: garden.openProjects.map { ProjectLine(project: $0, minutesToday: ledger.minutes(on: today, project: $0.id)) },
                archived: garden.projects.filter(\.isArchived)))
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    func bringBack(_ project: Project) async {
        do {
            try await repository.update { garden in
                guard let index = garden.projects.firstIndex(where: { $0.id == project.id }) else { return }
                garden.projects[index].isArchived = false
            }
        } catch {
            notices.say("That didn't save. Try it once more.")
        }
    }
}
