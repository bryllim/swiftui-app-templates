import Foundation
import Observation

struct DayEntry: Identifiable, Hashable, Sendable {
    let id: Habit.ID
    var name: String
    var part: DayPart
    var mark: DayMark
    /// 0 to 1, so a half-finished goal shows as half.
    var progress: Double
    var detail: String
    var isLit: Bool { mark == .lit }
}

struct DayContent: Hashable, Sendable {
    var title: String
    var summary: String
    var habits: [DayEntry]
}

/// One date from the year, with every habit there was then.
@MainActor
@Observable
final class DayViewModel: ScreenModel {
    /// `.empty` means there were no habits yet on this date.
    private(set) var state: LoadState<DayContent> = .loading
    private(set) var notice: Notice?

    let day: Day
    let repository: any HabitRepository
    private let time: any TimeSource

    init(day: Day, repository: any HabitRepository, time: any TimeSource) {
        self.day = day
        self.repository = repository
        self.time = time
    }

    func load() async {
        do {
            let journal = try await repository.journal()
            let clock = time.dayClock(rolloverHour: journal.settings.rolloverHour)
            let today = clock.day(at: time.now)
            let habits = journal.habits.compactMap { habit -> DayEntry? in
                let history = HabitHistory(habit, today: today, firstWeekday: journal.settings.firstWeekday)
                let mark = history.mark(on: day)
                guard mark != .outside else { return nil }
                return DayEntry(id: habit.id, name: habit.name, part: habit.part,
                                mark: mark, progress: habit.progress(on: day),
                                detail: Wording.reading(of: habit, history: history, on: day, clock: clock))
            }
            guard !habits.isEmpty else {
                state = .empty
                return
            }
            let title = day == today ? "Today" : day == today - 1 ? "Yesterday" : Wording.weekday(day)
            state = .loaded(DayContent(title: title, summary: Self.summary(habits), habits: habits))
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

    /// Lets a day that was kept but not recorded be put right later.
    func toggle(_ id: Habit.ID) async {
        let day = day
        let moment = time.now
        do {
            try await repository.update(id) { habit in
                if habit.isLit(on: day) { habit.putOut(on: day) } else { habit.light(on: day, at: moment) }
            }
            await load()
        } catch {
            notice = Notice("Lumen couldn't save that day. It's as it was.")
        }
    }

    func dismissNotice() {
        notice = nil
    }

    private static func summary(_ habits: [DayEntry]) -> String {
        let lit = habits.count(where: \.isLit)
        let due = habits.count { [.lit, .missed, .open].contains($0.mark) }
        if due == 0 { return "Nothing was due." }
        if lit == due { return "All done." }
        return "\(lit) of \(due) done."
    }
}
