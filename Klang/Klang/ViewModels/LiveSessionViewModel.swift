import Foundation
import Observation

/// What the live screen is doing right now.
enum LivePhase: Hashable, Sendable {
    case lifting
    case resting(RestTimer)
    /// Every planned set is done.
    case complete
}

@MainActor
@Observable
final class LiveSessionViewModel {
    private(set) var state: LoadState<ActiveSession> = .loading
    private(set) var preferences = Preferences()
    /// Records broken by the set just logged. Cleared when the next one starts.
    private(set) var freshRecords: [RecordKind] = []
    private var recordSet: LoggedSet?
    private(set) var notice: String?
    /// Counts logged sets and finished rests, for the view to hang haptics on.
    private(set) var logCount = 0
    private(set) var restsFinished = 0

    private var history: [Session] = []
    private var book = RecordBook()
    private let context: AppContext
    private var saveTask: Task<Void, Never>?
    private var restTask: Task<Void, Never>?

    init(context: AppContext) { self.context = context }

    var now: Date { context.now() }

    // MARK: What to show

    var phase: LivePhase {
        guard let active = state.value else { return .lifting }
        if let rest = active.rest { return .resting(rest) }
        return active.session.isComplete ? .complete : .lifting
    }

    var current: SessionExercise? { state.value?.current }
    /// 1-based number of the set about to be done.
    var setNumber: Int { (current?.sets.count ?? 0) + 1 }

    var rival: LoggedSet? {
        current.flatMap { SessionPlanner.rival(forSet: $0.sets.count, of: $0.exercise.id, in: history) }
    }

    var standing: Standing? {
        guard let active = state.value, let rival else { return nil }
        return SessionPlanner.standing(weight: active.weight, reps: active.reps, against: rival)
    }

    var effort: Double {
        guard let active = state.value else { return 0 }
        return SessionPlanner.effort(weight: active.weight, reps: active.reps, book: book)
    }

    var plates: PlateLoad? {
        guard let active = state.value, active.current?.exercise.equipment == .barbell else { return nil }
        return PlateLoad.solve(total: active.weight, bar: preferences.bar)
    }

    /// "New best, 151.7 kg max". A heavier weight is the bigger news, so it is named first.
    var recordText: String? {
        guard let kind = freshRecords.first, let set = recordSet else { return nil }
        switch kind {
        case .heaviest: return "Heaviest ever: \(WeightFormat.text(set.weight, in: preferences.unit))"
        case .estimatedMax:
            let best = WeightFormat.estimate(kilograms: OneRepMax.estimate(set) ?? 0, in: preferences.unit)
            return "New best: \(best) \(preferences.unit.symbol) max"
        case .mostReps: return "Most ever: \(set.reps) reps"
        }
    }

    var canUndo: Bool { !(state.value?.session.allSets.isEmpty ?? true) }

    // MARK: Loading

    func load() async {
        if state.needsSkeleton { state = .loading }
        do {
            let repository = context.repository
            let active = try await repository.activeSession()
            history = try await repository.sessions()
            preferences = try await repository.preferences()
            guard var active, !active.session.exercises.isEmpty else {
                state = .empty
                return
            }
            if active.weight.unit != preferences.unit, let exercise = active.current?.exercise {
                active.weight = LoadStepper.snap(active.weight, exercise: exercise, preferences: preferences)
            }
            state = .loaded(active)
            refreshBook()
            context.screen.keepAwake(true)
            resume()
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    /// Call when the app returns to the foreground: a rest that ended while away is over, not still running.
    func resume() {
        guard let rest = state.value?.rest else { return }
        if rest.isOver(at: context.now()) { endRest() } else { watchRest(rest) }
    }

    /// The screen is going away but the session is not.
    func leave() async {
        restTask?.cancel()
        context.screen.keepAwake(false)
        await saveTask?.value
    }

    // MARK: Dials

    func nudgeWeight(by steps: Int) {
        mutate { active in
            guard let exercise = active.current?.exercise else { return }
            active.weight = LoadStepper.nudge(active.weight, by: steps, exercise: exercise, preferences: preferences)
        }
    }

    func nudgeReps(by steps: Int) {
        mutate { $0.reps = Self.repRange.clamping($0.reps + steps) }
    }

    /// What the weight wheel shows `steps` away from where it stands. Nil past either end.
    func weight(at steps: Int) -> Weight? {
        guard let active = state.value, let exercise = active.current?.exercise else { return nil }
        guard steps != 0 else { return active.weight }
        func reached(_ steps: Int) -> Weight {
            LoadStepper.nudge(active.weight, by: steps, exercise: exercise, preferences: preferences)
        }
        let weight = reached(steps)
        // At an end every further step gives the same answer as the one before it.
        return weight == (abs(steps) == 1 ? active.weight : reached(steps - steps.signum())) ? nil : weight
    }

    func reps(at steps: Int) -> Int? {
        guard let reps = state.value?.reps, Self.repRange.contains(reps + steps) else { return nil }
        return reps + steps
    }

    private static let repRange = 0...99

    // MARK: Sets

    func logSet() {
        guard let active = state.value, let current = active.current, active.rest == nil else { return }
        let now = context.now()
        let set = LoggedSet(weight: active.weight, reps: active.reps, targetReps: current.targetReps, completedAt: now)
        mutate { active in
            active.session.exercises[active.exerciseIndex].sets.append(set)
            guard let next = SessionPlanner.nextIncomplete(after: active.exerciseIndex, in: active.session) else { return }
            if next != active.exerciseIndex {
                active.exerciseIndex = next
                SessionPlanner.load(&active, sessions: history, preferences: preferences)
            } else {
                active.reps = current.targetReps
            }
            if current.rest > 0 { active.rest = RestTimer(startedAt: now, duration: current.rest) }
        }
        if let session = state.value?.session {
            freshRecords = RecordBook.recordSets(in: history + [session])[set.id] ?? []
            recordSet = set
        }
        refreshBook()
        logCount += 1
        if let rest = state.value?.rest { watchRest(rest) }
    }

    /// Takes back the most recent set and puts its numbers on the dials.
    func undoLastSet() {
        mutate { active in
            let latest = active.session.exercises.enumerated()
                .compactMap { index, entry in entry.sets.last.map { (index, $0) } }
                .max { $0.1.completedAt < $1.1.completedAt }
            guard let (index, set) = latest else { return }
            active.session.exercises[index].sets.removeLast()
            active.exerciseIndex = index
            active.weight = set.weight
            active.reps = set.reps
            active.rest = nil
        }
        freshRecords = []
        stopWatchingRest()
        refreshBook()
    }

    func addSet() {
        mutate { $0.session.exercises[$0.exerciseIndex].targetSets += 1 }
    }

    func selectExercise(at index: Int) {
        mutate { active in
            guard active.session.exercises.indices.contains(index) else { return }
            active.exerciseIndex = index
            active.rest = nil
            // Going back to a finished lift means wanting another set of it.
            if active.session.exercises[index].isComplete { active.session.exercises[index].targetSets += 1 }
            SessionPlanner.load(&active, sessions: history, preferences: preferences)
        }
        stopWatchingRest()
        refreshBook()
    }

    // MARK: Rest

    func adjustRest(by seconds: TimeInterval) {
        let now = context.now()
        mutate { $0.rest?.extend(by: seconds, now: now) }
        resume()
    }

    func endRest() {
        guard state.value?.rest != nil else { return }
        mutate { $0.rest = nil }
        freshRecords = []
        restsFinished += 1
        stopWatchingRest()
    }

    private func watchRest(_ rest: RestTimer) {
        restTask?.cancel()
        if preferences.alertsWhenRestEnds { context.alerts.schedule(at: rest.endsAt, message: nextSetText) }
        let wait = rest.remaining(at: context.now())
        // Only a wake-up call. Whether rest is over is always asked of the dates.
        restTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.resume()
        }
    }

    private func stopWatchingRest() {
        restTask?.cancel()
        context.alerts.cancel()
    }

    /// "Set 4 of 5, 102.5 kg × 5". Used on the rest screen and in the alert.
    var nextSetText: String {
        guard let active = state.value, let current = active.current else { return "" }
        let load = active.weight.isZero ? "\(active.reps) reps"
            : "\(WeightFormat.text(active.weight, in: preferences.unit)) × \(active.reps)"
        return "Set \(current.sets.count + 1) of \(max(current.targetSets, current.sets.count + 1)), \(load)"
    }

    // MARK: Ending

    /// Files the session. Returns its id, or nil if it could not be saved or there was nothing in it.
    func finish() async -> Session.ID? {
        guard let active = state.value else { return nil }
        guard !active.session.allSets.isEmpty else {
            _ = await discard()
            return nil
        }
        var session = active.session
        session.exercises.removeAll { $0.sets.isEmpty }
        session.endedAt = session.endDate(finishingAt: context.now())
        await saveTask?.value
        do {
            // Session first: if the second write fails, saving again replaces it rather than losing it.
            try await context.repository.save(session)
            try await context.repository.saveActive(nil)
            close()
            return session.id
        } catch {
            notice = "Couldn’t file the session. It is still here, try again."
            return nil
        }
    }

    func discard() async -> Bool {
        await saveTask?.value
        do {
            try await context.repository.saveActive(nil)
            close()
            return true
        } catch {
            notice = FailureCopy.unsaved
            return false
        }
    }

    private func close() {
        stopWatchingRest()
        context.screen.keepAwake(false)
        notice = nil
        state = .empty
    }

    // MARK: Saving

    private func refreshBook() {
        guard let session = state.value?.session, let id = current?.exercise.id else { return }
        book = RecordBook.book(for: id, in: history + [session])
    }

    private func mutate(_ change: (inout ActiveSession) -> Void) {
        guard var active = state.value else { return }
        change(&active)
        active.touchedAt = context.now()
        guard active != state.value else { return }
        state = .loaded(active)
        save(active)
    }

    /// Writes go one after another. Unordered, a slow early write could land last and undo a set.
    private func save(_ active: ActiveSession) {
        let earlier = saveTask
        saveTask = Task { [weak self, repository = context.repository] in
            await earlier?.value
            // A newer change is already queued behind this one and contains it.
            guard let self, self.state.value == active else { return }
            do {
                try await repository.saveActive(active)
                self.notice = nil
            } catch {
                self.notice = "That set isn’t on disk yet. Keep going, the next one will try again."
            }
        }
    }

    /// For tests: waits until everything asked for so far is written.
    func waitForSaves() async { await saveTask?.value }
}

private extension ClosedRange {
    func clamping(_ value: Bound) -> Bound { Swift.min(Swift.max(value, lowerBound), upperBound) }
}
