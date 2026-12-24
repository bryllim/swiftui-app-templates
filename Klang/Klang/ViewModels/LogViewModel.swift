import Foundation
import Observation

struct LogContent: Sendable {
    let months: [TrainingMonth]
    let recordCounts: [Session.ID: Int]
    /// The most moved in one session, which every other session is measured against.
    let mostKilograms: Double
    let preferences: Preferences
}

@MainActor
@Observable
final class LogViewModel {
    private(set) var state: LoadState<LogContent> = .loading
    /// The session just deleted, for as long as it can still be brought back.
    private(set) var deleted: Session?
    private(set) var notice: String?
    private let context: AppContext

    var now: Date { context.now() }
    var calendar: Calendar { context.calendar }

    init(context: AppContext) { self.context = context }

    func load() async {
        if state.needsSkeleton { state = .loading }
        do {
            let sessions = try await context.repository.sessions()
            let preferences = try await context.repository.preferences()
            guard !sessions.isEmpty else {
                state = .empty
                return
            }
            let records = RecordBook.recordSets(in: sessions)
            let counts = sessions.map { session in (session.id, session.allSets.filter { records[$0.id] != nil }.count) }
            state = .loaded(LogContent(
                months: TrainingMonth.group(sessions, calendar: calendar),
                recordCounts: Dictionary(uniqueKeysWithValues: counts),
                mostKilograms: sessions.map(\.volumeInKilograms).max() ?? 0, preferences: preferences
            ))
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    // MARK: Deleting

    /// Deletes at once and keeps a copy. A question first would slow down every deletion to guard against the odd
    /// slip, and undo covers the slip as well.
    func delete(_ id: Session.ID) async -> Bool {
        guard let session = state.value?.months.lazy.flatMap(\.entries).first(where: { $0.id == id })?.session else { return false }
        do {
            try await context.repository.deleteSession(id: id)
            deleted = session
            notice = nil
            await load()
            return true
        } catch {
            notice = "Couldn’t delete it. The session is still in your log."
            return false
        }
    }

    func undoDelete() async -> Bool {
        guard let session = deleted else { return false }
        do {
            try await context.repository.save(session)
            deleted = nil
            notice = nil
            await load()
            return true
        } catch {
            notice = "Couldn’t bring it back. Try undo again."
            return false
        }
    }

    func forgetDeleted() {
        deleted = nil
        notice = nil
    }
}
