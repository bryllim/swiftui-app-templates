import Foundation
import Observation

struct SessionContent: Hashable, Sendable {
    var session: Session
    var project: Project
    /// What it can be moved to: every open project, and the one it is in even if that is archived.
    var projects: [Project]
}

/// One session, read and corrected in a sheet. Nothing is kept until Save, and then it can be undone.
@MainActor
@Observable
final class SessionViewModel {
    private(set) var state = LoadState<SessionContent>.loading
    private(set) var isSaving = false
    var minutes = 25
    var projectID: Project.ID?
    var note = ""

    let id: Session.ID
    let time: any TimeSource
    private let repository: any GardenRepository
    private let notices: NoticeViewModel

    init(_ id: Session.ID, repository: any GardenRepository, time: any TimeSource, notices: NoticeViewModel) {
        self.id = id
        self.repository = repository
        self.time = time
        self.notices = notices
    }

    /// Reads it once. A sheet in use must not have its fields changed under the person's hands.
    func load() async {
        do {
            let garden = try await repository.garden()
            guard let session = garden.sessions.first(where: { $0.id == id }), let project = garden.project(session.projectID) else {
                state = .empty
                return
            }
            (minutes, projectID, note) = (session.minutes, session.projectID, session.note)
            state = .loaded(SessionContent(session: session, project: project,
                                           projects: garden.projects.filter { !$0.isArchived || $0.id == project.id }))
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    /// Every length it can be corrected to.
    var lengths: [Int] { state.value?.session.lengths(at: time.now) ?? BasaltSettings.focusChoices }

    /// The session as it will be if it is saved now.
    var draft: Session? { state.value.map { corrected($0.session) } }

    var isChanged: Bool { draft != state.value?.session }

    private func corrected(_ session: Session) -> Session {
        var next = session.corrected(minutes: minutes)
        next.projectID = projectID ?? session.projectID
        next.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return next
    }

    /// - Returns: Whether the sheet can close.
    func save() async -> Bool {
        guard let before = state.value?.session, !isSaving else { return false }
        let after = corrected(before)
        guard after != before else { return true }
        return await change("Session changed", before: before) { $0.restore(after) }
    }

    func delete() async -> Bool {
        guard let before = state.value?.session, !isSaving else { return false }
        return await change("Session deleted", before: before) { garden in garden.sessions.removeAll { $0.id == before.id } }
    }

    private func change(_ words: String, before: Session, _ edit: @escaping @Sendable (inout Garden) -> Void) async -> Bool {
        isSaving = true
        defer { isSaving = false }
        do {
            try await repository.update(edit)
            notices.offerUndo(words, to: .session(before))
            return true
        } catch {
            notices.say("That didn't save. Try it once more.")
            return false
        }
    }
}
