import Foundation
import Observation

/// One day of the current week, as a point of light.
struct WeekPoint: Identifiable, Hashable, Sendable {
    var day: Day
    /// 0 to 1.
    var level: Double
    /// False for days off, days before the habit began and days still to come.
    var isAsked: Bool
    var id: Day { day }
}

struct HomeHabit: Identifiable, Hashable, Sendable {
    let id: Habit.ID
    var name: String
    var part: DayPart
    var goal: Goal?
    var amount: Int
    var isLit: Bool
    /// The one line under the name: the run, or how far along a goal is.
    var caption: String
    var week: [WeekPoint]
    var schedule: Schedule
    /// The schedule and goal in words, as the habit's own screen shows them.
    var routine: String
    /// Why nothing is asked today. `nil` when something is.
    var rest: String?

    /// How full the light is, 0 to 1.
    var progress: Double {
        if isLit { return 1 }
        return goal.map { min(Double(amount) / Double($0.amount), 1) } ?? 0
    }
}

struct HomeContent: Hashable, Sendable {
    var day: Day
    var title: String
    var summary: String
    /// Set in the small hours, when the date on screen is not the date on the wall.
    var lateNote: String?
    var habits: [HomeHabit]
    var resting: [HomeHabit]

    var all: [HomeHabit] { habits + resting }
    var litCount: Int { habits.count(where: \.isLit) }
    var isEverythingLit: Bool { !habits.isEmpty && litCount == habits.count }
    /// How bright the day is so far, 0 to 1. Half-finished goals count for their part.
    var brightness: Double {
        habits.isEmpty ? 0 : habits.reduce(0) { $0 + $1.progress } / Double(habits.count)
    }
    /// The average warmth of what is lit, 0 to 1.
    var warmth: Double {
        let total = habits.reduce(0) { $0 + $1.progress }
        return total == 0 ? 0.5 : habits.reduce(0) { $0 + $1.progress * $1.part.warmth } / total
    }
    /// Where to open: the first thing still to do.
    var firstUnlit: HomeHabit.ID? { habits.first { !$0.isLit }?.id ?? habits.first?.id }

    init(journal: Journal, now: Date, clock: DayClock) {
        let day = clock.day(at: now)
        self.day = day
        title = Wording.weekday(day)

        let all = journal.habits.map { habit -> HomeHabit in
            let history = HabitHistory(habit, today: day, firstWeekday: journal.settings.firstWeekday)
            let monday = day.startOfWeek(journal.settings.firstWeekday)
            return HomeHabit(
                id: habit.id, name: habit.name, part: habit.part, goal: habit.goal,
                amount: habit.amount(on: day), isLit: habit.isLit(on: day),
                caption: Wording.caption(habit, history: history, on: day),
                week: (0..<7).map { offset in
                    let mark = history.mark(on: monday + offset)
                    return WeekPoint(day: monday + offset, level: habit.progress(on: monday + offset),
                                     isAsked: ![.rest, .paused, .outside].contains(mark))
                },
                schedule: habit.schedule,
                routine: Wording.routine(habit, firstWeekday: journal.settings.firstWeekday),
                rest: Self.restingReason(habit, history, on: day))
        }
        habits = all.filter { $0.rest == nil }
        resting = all.filter { $0.rest != nil }
        summary = Wording.progress(lit: habits.count(where: \.isLit), due: habits.count)
        if clock.isAfterMidnight(at: now) {
            let time = Wording.time(now, in: clock.timeZone)
            lateNote = "It's \(time). \(title) stays open until \(Wording.hour(clock.rolloverHour))."
        }
    }

    /// Why a habit is not asked for today, or `nil` if it is due.
    /// A habit that was done anyway always counts as due.
    private static func restingReason(_ habit: Habit, _ history: HabitHistory, on day: Day) -> String? {
        if habit.isLit(on: day) { return nil }
        if habit.isPaused(on: day) {
            return habit.openPause.map { "Paused since \(Wording.dayAndMonth($0.from))" } ?? "Paused"
        }
        if let week = history.weekProgress(containing: day) {
            return week.isMet ? "\(week.done) of \(week.target) this week, done" : nil
        }
        let schedule = habit.schedule(on: day)
        guard !schedule.asks(for: day) else { return nil }
        let next = (1...7).map { day + $0 }.first { schedule.asks(for: $0) }
        return next.map { $0 == day + 1 ? "Back tomorrow" : "Back on \(Wording.weekday($0))" }
    }
}

@MainActor
@Observable
final class HomeViewModel: ScreenModel {
    private(set) var state: LoadState<HomeContent> = .loading
    private(set) var notice: Notice?

    let repository: any HabitRepository
    private let time: any TimeSource

    init(repository: any HabitRepository, time: any TimeSource) {
        self.repository = repository
        self.time = time
    }

    func load() async {
        do {
            let journal = try await repository.journal()
            guard !journal.habits.isEmpty else {
                state = .empty
                return
            }
            let clock = time.dayClock(rolloverHour: journal.settings.rolloverHour)
            state = .loaded(HomeContent(journal: journal, now: time.now, clock: clock))
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    func retry() async {
        state = .loading
        await load()
    }

    /// Leaves a damaged journal behind, kept under another name, and opens an empty one.
    /// Returns false if that couldn't be done, in which case nothing has changed.
    func startOver() async -> Bool {
        do {
            try await repository.startOver()
        } catch RepositoryError.stillReadable {
            // It opens after all, so what is in it is shown instead.
        } catch {
            return false
        }
        await load()
        return true
    }

    /// Lights a habit for the day on screen, which is the one the user means even
    /// if the day ends while their finger is down.
    @discardableResult
    func light(_ id: Habit.ID) async -> Bool {
        guard let day = state.value?.day else { return false }
        let moment = time.now
        return await change(id, failure: "That didn't save. Try it once more.") {
            $0.light(on: day, at: moment)
        }
    }

    @discardableResult
    func putOut(_ id: Habit.ID) async -> Bool {
        guard let day = state.value?.day else { return false }
        return await change(id, failure: "That didn't save. It is still marked as done.") {
            $0.putOut(on: day)
        }
    }

    /// Records how far along a counted habit is.
    @discardableResult
    func setAmount(_ amount: Int, for id: Habit.ID) async -> Bool {
        guard let day = state.value?.day else { return false }
        let moment = time.now
        return await change(id, failure: "That didn't save. The count is as it was.") {
            $0.setAmount(amount, on: day, at: moment)
        }
    }

    func dismissNotice() {
        notice = nil
    }

    /// Sleeps until the day ends, then turns the page. Restarted by the view
    /// whenever the day changes or the app returns to the foreground.
    func waitForRollover() async {
        guard let hour = try? await repository.journal().settings.rolloverHour else { return }
        let end = time.dayClock(rolloverHour: hour).nextRollover(after: time.now)
        try? await Task.sleep(for: .seconds(max(end.timeIntervalSince(time.now), 1)))
        guard !Task.isCancelled else { return }
        await load()
    }

    private func change(_ id: Habit.ID, failure: String,
                        _ edit: @escaping @Sendable (inout Habit) -> Void) async -> Bool {
        do {
            try await repository.update(id, edit)
            // The change feed would get here too, but the light must not dip
            // between the finger lifting and the feed arriving.
            await load()
            return true
        } catch {
            notice = Notice(failure)
            return false
        }
    }
}
