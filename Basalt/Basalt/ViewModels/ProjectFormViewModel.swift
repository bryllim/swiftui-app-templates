import Foundation
import Observation

/// A project being added or changed.
@MainActor
@Observable
final class ProjectFormViewModel {
    enum Mode: Hashable, Sendable {
        case create
        case edit(Project.ID)
    }

    /// Whether what is stored has been read. The fields themselves are below.
    private(set) var state = LoadState<Project>.loading
    private(set) var isSaving = false
    /// Set by a try to save without a name, and cleared by typing one.
    private(set) var needsName = false
    var name = "" { didSet { if !trimmedName.isEmpty { needsName = false } } }
    var dailyAim = 30
    var stone = Pebble.egg

    let mode: Mode
    static let aims = [0, 10, 15, 20, 25, 30, 45, 60, 75, 90, 120, 150, 180, 240]

    private let repository: any GardenRepository
    private let notices: NoticeViewModel

    init(_ mode: Mode, repository: any GardenRepository, notices: NoticeViewModel) {
        self.mode = mode
        self.repository = repository
        self.notices = notices
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Reads it once, so the fields are never changed under the person's hands.
    func load() async {
        do {
            let garden = try await repository.garden()
            switch mode {
            case .create:
                stone = garden.nextStone
                state = .loaded(Project(name: "", dailyAim: dailyAim, stone: stone))
            case .edit(let id):
                guard let project = garden.project(id) else {
                    state = .empty
                    return
                }
                (name, dailyAim, stone) = (project.name, project.dailyAim, project.stone)
                state = .loaded(project)
            }
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    /// - Returns: Whether the sheet can close.
    func save() async -> Bool {
        guard let project = state.value, !isSaving else { return false }
        guard !trimmedName.isEmpty else {
            needsName = true
            return false
        }
        let next = Project(id: project.id, name: trimmedName, dailyAim: dailyAim, stone: stone, isArchived: project.isArchived)
        let isNew = mode == .create
        guard isNew || next != project else { return true }
        return await change { garden in
            garden.restore(next)
            // Someone who has just added a project means to work on it.
            if isNew { garden.chosen = next.id }
        }
    }

    func archive() async -> Bool {
        guard let project = state.value, mode != .create, !isSaving else { return false }
        let isSaved = await change { garden in
            guard let index = garden.projects.firstIndex(where: { $0.id == project.id }) else { return }
            garden.projects[index].isArchived = true
        }
        guard isSaved else { return false }
        notices.offerUndo("\(project.name) archived", to: .project(project))
        return true
    }

    private func change(_ edit: @escaping @Sendable (inout Garden) -> Void) async -> Bool {
        isSaving = true
        defer { isSaving = false }
        do {
            try await repository.update(edit)
            return true
        } catch {
            notices.say("That didn't save. Try it once more.")
            return false
        }
    }
}
