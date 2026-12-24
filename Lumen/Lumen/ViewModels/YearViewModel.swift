import Foundation
import Observation

struct YearContent: Hashable, Sendable {
    /// One habit the year can be narrowed to, or all of them when `id` is nil.
    struct Choice: Hashable, Sendable, Identifiable {
        var id: Habit.ID?
        var name: String

        static let all = Choice(id: nil, name: "All")
    }

    var today: Day
    var year: Int
    /// The first year with anything in it.
    var firstYear: Int
    var choices: [Choice]
    var choice: Choice
    /// Every day of the year, including those still to come.
    var days: [DaySummary]

    var hasEarlier: Bool { year > firstYear }
    var hasLater: Bool { year < today.year }

    init(journal: Journal, today: Day, year: Int, choice: Habit.ID?) {
        self.today = today
        self.year = year
        firstYear = min(journal.habits.map(\.startedOn.year).min() ?? today.year, today.year)
        choices = [.all] + journal.habits.map { Choice(id: $0.id, name: $0.name) }
        self.choice = choices.first { $0.id == choice } ?? .all
        let histories = journal.habits.filter { choice == nil || $0.id == choice }
            .map { HabitHistory($0, today: today, firstWeekday: journal.settings.firstWeekday) }
        let newYear = Day(year, 1, 1)
        days = (0..<(Day(year + 1, 1, 1) - newYear)).map { DaySummary(day: newYear + $0, histories: histories) }
    }

    var summary: String {
        let count = days.count(where: \.isFull)
        let ending = year == today.year ? " so far" : ""
        if choice.id != nil { return "Done on \(Wording.plural(count, "day"))\(ending)" }
        return count == 0 ? "No full days yet" : "\(Wording.plural(count, "full day"))\(ending)"
    }
}

@MainActor
@Observable
final class YearViewModel: ScreenModel {
    private(set) var state: LoadState<YearContent> = .loading
    /// The day being read. Nil while the year speaks for itself.
    private(set) var selected: Day?

    let repository: any HabitRepository
    private let time: any TimeSource
    private var journal = Journal()
    private var year: Int?
    private var choice: Habit.ID?

    init(repository: any HabitRepository, time: any TimeSource) {
        self.repository = repository
        self.time = time
    }

    /// The year that will be shown, known before anything has loaded.
    var openingYear: Int { year ?? clock.day(at: time.now).year }

    private var clock: DayClock { time.dayClock(rolloverHour: journal.settings.rolloverHour) }

    func load() async {
        do {
            journal = try await repository.journal()
            guard !journal.habits.isEmpty else {
                state = .empty
                return
            }
            refresh()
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

    /// Works the year out again from the journal already in hand.
    private func refresh() {
        let today = clock.day(at: time.now)
        // The habit may have been deleted since it was chosen.
        if let id = choice, journal.habit(id) == nil { choice = nil }
        state = .loaded(YearContent(journal: journal, today: today, year: year ?? today.year, choice: choice))
    }

    func show(_ habit: Habit.ID?) {
        choice = habit
        if state.value != nil { refresh() }
    }

    func turn(by years: Int) {
        guard let content = state.value else { return }
        let wanted = min(max(content.year + years, content.firstYear), content.today.year)
        // Nil follows the calendar into the next year by itself.
        year = wanted == content.today.year ? nil : wanted
        selected = nil
        refresh()
    }

    // MARK: Reading a day

    /// Days still to come have nothing to say, so the reading stops at today.
    func select(_ day: Day?) {
        guard let content = state.value, let first = content.days.first?.day, let last = content.days.last?.day else { return }
        selected = day.map { min(max($0, first), min(last, content.today)) }
    }

    func step(by days: Int) {
        guard let content = state.value else { return }
        select(selected.map { $0 + days } ?? content.today)
    }

    /// What the selected day amounted to, in a few words.
    var reading: String? {
        guard let selected, let content = state.value else { return nil }
        if let id = choice, let habit = journal.habit(id) {
            return Wording.reading(of: habit, history: history(habit, on: content.today), on: selected, clock: clock)
        }
        let summary = DaySummary(day: selected, histories: journal.habits.map { history($0, on: content.today) })
        return summary.due == 0 ? "Nothing was due" : Wording.progress(lit: summary.lit, due: summary.due)
    }

    private func history(_ habit: Habit, on today: Day) -> HabitHistory {
        HabitHistory(habit, today: today, firstWeekday: journal.settings.firstWeekday)
    }
}
