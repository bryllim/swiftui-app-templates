import Foundation
import Observation

/// A project as the home screen needs it.
struct ProjectLine: Identifiable, Hashable, Sendable {
    var project: Project
    var minutesToday: Int
    var id: Project.ID { project.id }
}

struct HomeContent: Hashable, Sendable {
    var project: Project
    var projects: [ProjectLine]
    var minutesToday: Int
    var dailyAim: Int
    var streak: Int

    /// Stands in for the real one while it loads, so the marks on the sand are as long as the words will be.
    static let outline = HomeContent(project: SampleGarden.projects[0], projects: [], minutesToday: 100, dailyAim: 180, streak: 0)
}

/// What is going on in the sand. Everything on the home screen follows from it.
enum FocusPhase: Hashable, Sendable {
    /// Choosing how long.
    case setting
    case working, paused
    case resting
    case finished
}

/// Sets, runs and ends sessions. It never counts seconds: it asks `Running` what the time makes of it.
@MainActor
@Observable
final class FocusViewModel {
    struct Finish: Hashable, Sendable {
        var session: Session
        var project: Project
        var isLongRestNext: Bool
        var restMinutes: Int
    }

    private(set) var state = LoadState<HomeContent>.loading
    private(set) var running: Running?
    private(set) var finish: Finish?
    private(set) var dial = MinuteDial(minutes: 25)
    /// Goes up by one each time a session or a break runs out while someone is there to hear it.
    private(set) var endings = 0

    let repository: any GardenRepository
    let time: any TimeSource
    private let notices: NoticeViewModel
    private let reminder: any Reminder
    private var settings = BasaltSettings()
    private var hasSetDial = false
    private var alarm: Task<Void, Never>?

    init(repository: any GardenRepository, time: any TimeSource, notices: NoticeViewModel, reminder: any Reminder = SilentReminder()) {
        self.repository = repository
        self.time = time
        self.notices = notices
        self.reminder = reminder
    }

    var phase: FocusPhase {
        if finish != nil { return .finished }
        guard let running else { return .setting }
        if running.isPaused { return .paused }
        return running.isRest ? .resting : .working
    }

    /// Whose stone is in the sand.
    var project: Project? {
        if let finish { return finish.project }
        if case .focus(let id) = running?.kind, let line = state.value?.projects.first(where: { $0.id == id }) { return line.project }
        return state.value?.project
    }

    // MARK: Loading

    func observe() async {
        // Subscribing first means a change made during the initial load is not missed.
        let changes = await repository.changes()
        await load()
        for await _ in changes { await load() }
    }

    func load() async {
        do {
            let garden = try await repository.garden()
            // Until the dial has been touched it follows the length set in Settings.
            if garden.settings.focusMinutes != settings.focusMinutes { hasSetDial = false }
            let wanted = settings.notifies
            settings = garden.settings
            running = garden.running
            if let kept = finish?.session, let stored = garden.sessions.first(where: { $0.id == kept.id }) { finish?.session = stored }
            state = content(of: garden).map { .loaded($0) } ?? .empty
            if !hasSetDial { dial = MinuteDial(minutes: garden.settings.focusMinutes) }
            // Turned on in the middle of a session, it covers that one too.
            if settings.notifies, !wanted, let running, !running.isOver(at: time.now) { await remind(running) }
            await settle()
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    /// Leaves a damaged garden behind, kept under another name, and opens an empty one.
    /// - Returns: Whether the sheet that asked can close. If not, nothing has changed.
    func startOver() async -> Bool {
        do {
            try await repository.startOver()
            // Whatever was going on belonged to the old garden, and so does a notification still waiting to say it is over.
            alarm?.cancel()
            (running, finish, hasSetDial) = (nil, nil, false)
            await reminder.cancel()
        } catch RepositoryError.stillReadable {
            // It opens after all, so what is in it is shown instead.
        } catch {
            notices.say("That didn't work. The garden is as it was.")
            return false
        }
        await load()
        return true
    }

    private func content(of garden: Garden) -> HomeContent? {
        guard let project = garden.chosenProject else { return nil }
        let ledger = Ledger(sessions: garden.sessions, timeZone: time.timeZone), today = ledger.day(of: time.now)
        return HomeContent(
            project: project,
            projects: garden.openProjects.map { ProjectLine(project: $0, minutesToday: ledger.minutes(on: today, project: $0.id)) },
            minutesToday: ledger.minutes(on: today), dailyAim: garden.settings.dailyAim, streak: ledger.streak(today: today))
    }

    // MARK: Setting

    /// - Returns: The minutes if they changed, so the view can let them be felt.
    @discardableResult
    func turnDial(to angle: Double) -> Int? {
        let before = dial.minutes
        dial.turn(to: angle)
        hasSetDial = true
        return dial.minutes == before ? nil : dial.minutes
    }

    func releaseDial() { dial.release() }

    func setMinutes(_ minutes: Int) {
        dial = MinuteDial(minutes: minutes)
        hasSetDial = true
    }

    func choose(_ id: Project.ID) async {
        await change { $0.chosen = id }
    }

    /// The new one is what the next session is for.
    func addProject(named name: String) async {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        await change { garden in
            let project = Project(name: name, stone: garden.nextStone)
            garden.projects.append(project)
            garden.chosen = project.id
        }
    }

    // MARK: Running

    func start() async {
        guard running == nil, let project = state.value?.project else { return }
        finish = nil
        await begin(Running(kind: .focus(project.id), planned: Double(dial.minutes) * 60, startedAt: time.now))
    }

    func startRest() async {
        guard running == nil, let finish else { return }
        self.finish = nil
        await begin(Running(kind: .rest(isLong: finish.isLongRestNext), planned: Double(finish.restMinutes) * 60, startedAt: time.now))
    }

    func togglePause() async {
        guard var next = running else { return }
        let now = time.now
        if next.isPaused { next.resume(at: now) } else { next.pause(at: now) }
        await begin(next)
    }

    /// Ends a session early, or a break. What was given to it is kept.
    func end() async {
        guard let ending = running else { return }
        await close(ending)
    }

    func dismissFinish() { finish = nil }

    /// Closes a session whose time is up. Called when its alarm goes, and whenever the app comes back.
    func settle() async {
        if let running, running.isOver(at: time.now) { await close(running) } else { setAlarm() }
    }

    private func begin(_ next: Running) async {
        running = next
        setAlarm()
        if await change({ $0.running = next }) { await remind(next) }
    }

    /// Asks for a notification at the end, if the person wants them.
    private func remind(_ next: Running) async {
        guard settings.notifies, let end = next.endsAt else { return await reminder.cancel() }
        let words = Wording.reminder(isRest: next.isRest, minutes: Int(next.planned / 60), project: project?.name ?? "")
        await reminder.say(words.title, words.body, at: end, withSound: settings.ending.hasSound)
    }

    private func close(_ ending: Running) async {
        alarm?.cancel()
        let now = time.now, session = ending.session(endedAt: now)
        let owner = project
        // One that ran out hours ago is only written down. Nobody needs a sound for it.
        if let end = ending.endsAt, ending.isOver(at: now), now.timeIntervalSince(end) < 3 { endings += 1 }
        running = nil
        await reminder.cancel()
        let isSaved = await change { garden in
            // Two calls can race to close the same session; only the first may keep it.
            guard garden.running?.id == ending.id else { return }
            garden.running = nil
            if let session { garden.sessions.append(session) }
        }
        guard isSaved, let session, let owner, let garden = try? await repository.garden() else { return }
        let ledger = Ledger(sessions: garden.sessions, timeZone: time.timeZone)
        let isLong = session.isFull && ledger.isLongRestDue(today: ledger.day(of: now), every: settings.longRestEvery)
        finish = Finish(session: session, project: owner, isLongRestNext: isLong,
                        restMinutes: isLong ? settings.longRestMinutes : settings.restMinutes)
    }

    private func setAlarm() {
        alarm?.cancel()
        guard let end = running?.endsAt else { return }
        let wait = max(end.timeIntervalSince(time.now), 0) + 0.02
        alarm = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            await self?.settle()
        }
    }

    @discardableResult
    private func change(_ edit: @escaping @Sendable (inout Garden) -> Void) async -> Bool {
        do {
            try await repository.update(edit)
            return true
        } catch {
            notices.say("That didn't save. Try it once more.")
            // Whatever was shown early goes back to what is really stored.
            running = try? await repository.garden().running
            return false
        }
    }
}
