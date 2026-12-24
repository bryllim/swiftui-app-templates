import Foundation
import Observation

/// One line of a routine, with the weight the lifter will be asked to start on.
struct PlannedLift: Identifiable, Hashable, Sendable {
    let id: RoutineItem.ID
    let exercise: Exercise
    let sets: Int
    let reps: Int
    let weight: Weight
}

struct RoutineSummary: Identifiable, Hashable, Sendable {
    let routine: Routine
    let lifts: [PlannedLift]
    let lastDone: Date?

    var id: Routine.ID { routine.id }
}

struct StartContent: Sendable {
    var routines: [RoutineSummary]
    var last: Session?
    var week: WeekLoad
    var active: ActiveSession?
    var preferences: Preferences
}

@MainActor
@Observable
final class StartViewModel {
    private(set) var state: LoadState<StartContent> = .loading
    private(set) var selectedID: Routine.ID?
    /// Set when starting or discarding could not be saved.
    private(set) var notice: String?

    private let context: AppContext
    var now: Date { context.now() }
    var calendar: Calendar { context.calendar }

    init(context: AppContext) { self.context = context }

    var selected: RoutineSummary? {
        guard let content = state.value else { return nil }
        return content.routines.first { $0.id == selectedID } ?? content.routines.first
    }

    func load() async {
        if state.needsSkeleton { state = .loading }
        do {
            let repository = context.repository
            let routines = try await repository.routines(), sessions = try await repository.sessions()
            let active = try await repository.activeSession(), preferences = try await repository.preferences()
            guard !routines.isEmpty || active != nil else {
                state = .empty
                return
            }
            if !routines.contains(where: { $0.id == selectedID }) {
                selectedID = Self.nextUp(routines: routines, sessions: sessions)?.id
            }
            state = .loaded(StartContent(
                routines: routines.map { Self.summary($0, sessions: sessions, preferences: preferences) },
                last: sessions.first, week: WeekLoad(sessions: sessions, now: context.now(), calendar: context.calendar),
                active: active, preferences: preferences
            ))
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    func select(_ id: Routine.ID) { selectedID = id }

    /// Builds and stores the session before the screen opens, so even a crash on the first set can be resumed.
    func begin() async -> Bool {
        guard let routine = selected?.routine, !routine.items.isEmpty else { return false }
        do {
            let sessions = try await context.repository.sessions()
            let preferences = try await context.repository.preferences()
            let active = SessionPlanner.begin(routine, sessions: sessions, preferences: preferences, now: context.now())
            try await context.repository.saveActive(active)
            notice = nil
            return true
        } catch {
            notice = "Couldn’t start the session. Check there is space left on the phone and try again."
            return false
        }
    }

    func discardActive() async {
        do {
            try await context.repository.saveActive(nil)
            notice = nil
            // The next-up choice may have been waiting behind the unfinished session.
            await load()
        } catch {
            notice = FailureCopy.unsaved
        }
    }

    /// Whatever follows the last routine trained, wrapping round. A split is a rotation, not a weekday.
    static func nextUp(routines: [Routine], sessions: [Session]) -> Routine? {
        let ids = Set(routines.map(\.id))
        guard let last = sessions.first(where: { $0.routineID.map(ids.contains) ?? false }),
              let index = routines.firstIndex(where: { $0.id == last.routineID }) else { return routines.first }
        return routines[(index + 1) % routines.count]
    }

    private static func summary(_ routine: Routine, sessions: [Session], preferences: Preferences) -> RoutineSummary {
        RoutineSummary(
            routine: routine,
            lifts: routine.items.map { item in
                PlannedLift(id: item.id, exercise: item.exercise, sets: item.sets, reps: item.reps,
                            weight: SessionPlanner.openingWeight(for: item.exercise, starting: item.startingWeight,
                                                                 sessions: sessions, preferences: preferences))
            },
            lastDone: sessions.first { $0.routineID == routine.id }?.startedAt
        )
    }
}
