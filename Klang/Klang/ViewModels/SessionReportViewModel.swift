import Foundation
import Observation

struct SessionReport: Sendable {
    let session: Session
    let records: [LoggedSet.ID: [RecordKind]]
    /// Change in volume from the previous run of the same routine, in kilograms.
    let volumeChange: Double?
    let preferences: Preferences

    var recordCount: Int { records.count }
}

/// One finished session. Used by the log and by the screen that closes a workout.
@MainActor
@Observable
final class SessionReportViewModel {
    private(set) var state: LoadState<SessionReport> = .loading
    private(set) var notice: String?
    let sessionID: Session.ID
    private let context: AppContext

    var now: Date { context.now() }
    var calendar: Calendar { context.calendar }

    init(sessionID: Session.ID, context: AppContext) {
        self.sessionID = sessionID
        self.context = context
    }

    func load() async {
        if state.needsSkeleton { state = .loading }
        do {
            let sessions = try await context.repository.sessions()
            let preferences = try await context.repository.preferences()
            guard let session = sessions.first(where: { $0.id == sessionID }) else {
                state = .empty
                return
            }
            let ids = Set(session.allSets.map(\.id))
            let previous = sessions.first {
                $0.routineID != nil && $0.routineID == session.routineID && $0.startedAt < session.startedAt
            }
            state = .loaded(SessionReport(
                session: session, records: RecordBook.recordSets(in: sessions).filter { ids.contains($0.key) },
                volumeChange: previous.map { session.volumeInKilograms - $0.volumeInKilograms }, preferences: preferences
            ))
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    func delete() async -> Bool {
        do {
            try await context.repository.deleteSession(id: sessionID)
            return true
        } catch {
            notice = "Couldn’t delete it. The session is still in your log."
            return false
        }
    }
}
