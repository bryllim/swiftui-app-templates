import Foundation
import Observation

struct HistoryWeek: Identifiable, Hashable, Sendable {
    struct Entry: Hashable, Sendable {
        var mark: DayMark
        /// 0 to 1, so a half-finished goal shows as half.
        var progress: Double
    }

    var start: Day
    var days: [Entry]
    /// How much of what the week asked for was done. Nil when it asked for nothing.
    var brightness: Double?
    var id: Day { start }
}

struct NoteEntry: Identifiable, Hashable, Sendable {
    let id: HabitNote.ID
    var date: String
    var text: String
}

struct HabitDetailContent: Hashable, Sendable {
    var id: Habit.ID
    var name: String
    var warmth: Double
    var today: Day
    /// How much of today is done, 0 to 1.
    var progress: Double
    var schedule: String
    var isPaused: Bool
    var current: Run
    var best: Run
    var totalLit: Int
    /// What the curve shows, in a sentence.
    var trend: String
    /// The streak and the total.
    var record: String
    /// Oldest first; always whole weeks.
    var weeks: [HistoryWeek]
    /// What happened on each of those days, already in words.
    var readings: [Day: String]
    var notes: [NoteEntry]

    static let weekCount = 12

    init(habit: Habit, settings: LumenSettings, today: Day, clock: DayClock) {
        let history = HabitHistory(habit, today: today, firstWeekday: settings.firstWeekday)
        id = habit.id
        name = habit.name
        warmth = habit.part.warmth
        self.today = today
        progress = habit.progress(on: today)
        schedule = Wording.routine(habit, firstWeekday: settings.firstWeekday)
        isPaused = habit.isPaused(on: today)
        (current, best) = history.runs
        totalLit = history.totalLit
        trend = Self.trend(habit, history: history, today: today)
        record = Wording.record(current: current, best: best, total: totalLit, since: habit.startedOn)

        let firstWeek = today.startOfWeek(settings.firstWeekday) - 7 * (Self.weekCount - 1)
        weeks = (0..<Self.weekCount).map { index in
            let start = firstWeek + index * 7
            return HistoryWeek(start: start, days: (0..<7).map {
                .init(mark: history.mark(on: start + $0), progress: habit.progress(on: start + $0))
            }, brightness: history.brightness(ofWeekFrom: start))
        }
        readings = Dictionary(uniqueKeysWithValues: (0..<(7 * Self.weekCount)).map {
            (firstWeek + $0, Wording.reading(of: habit, history: history, on: firstWeek + $0, clock: clock))
        })
        notes = habit.notes.map { NoteEntry(id: $0.id, date: Wording.shortDate($0.day), text: $0.text) }
    }

    func mark(on day: Day) -> DayMark {
        guard let first = weeks.first?.start else { return .outside }
        let offset = day - first
        guard offset >= 0, offset / 7 < weeks.count else { return .outside }
        return weeks[offset / 7].days[offset % 7].mark
    }

    private static func trend(_ habit: Habit, history: HabitHistory, today: Day) -> String {
        if habit.isPaused(on: today), let pause = habit.openPause {
            return "Paused since \(Wording.dayAndMonth(pause.from)). Paused days don't count against it."
        }
        guard let recent = history.tally(from: today - 27, days: 28) else {
            return "Started on \(Wording.dayAndMonth(habit.startedOn)). Four weeks in, this will say how it's going."
        }
        return Wording.trend(recent, before: history.tally(from: today - 55, days: 28))
    }
}

@MainActor
@Observable
final class HabitDetailViewModel: ScreenModel {
    /// `.empty` means the habit no longer exists.
    private(set) var state: LoadState<HabitDetailContent> = .loading
    private(set) var notice: Notice?
    private(set) var selectedDay: Day?
    var noteDraft = ""

    let habitID: Habit.ID
    let repository: any HabitRepository
    private let time: any TimeSource

    init(habitID: Habit.ID, repository: any HabitRepository, time: any TimeSource) {
        self.habitID = habitID
        self.repository = repository
        self.time = time
    }

    func load() async {
        do {
            let journal = try await repository.journal()
            guard let habit = journal.habit(habitID) else {
                state = .empty
                return
            }
            let clock = time.dayClock(rolloverHour: journal.settings.rolloverHour)
            state = .loaded(HabitDetailContent(habit: habit, settings: journal.settings,
                                               today: clock.day(at: time.now), clock: clock))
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

    // MARK: History

    /// The day being read out under the curve. Today, until the user picks another.
    var focusedDay: Day? { selectedDay ?? state.value?.today }

    func select(_ day: Day) {
        guard let content = state.value, let first = content.weeks.first?.start else { return }
        selectedDay = min(max(day, first), content.today)
    }

    func step(by days: Int) {
        guard let focusedDay else { return }
        select(focusedDay + days)
    }

    /// Whether the focused day can be changed by hand. Days before the habit
    /// began stay as they are.
    var canToggleFocusedDay: Bool {
        guard let content = state.value, let focusedDay else { return false }
        return content.mark(on: focusedDay) != .outside
    }

    func toggleFocusedDay() async {
        guard canToggleFocusedDay, let focusedDay else { return }
        await toggle(focusedDay)
    }

    private func toggle(_ day: Day) async {
        let moment = time.now
        await change("Lumen couldn't save that day. It's as it was.") { habit in
            if habit.isLit(on: day) { habit.putOut(on: day) } else { habit.light(on: day, at: moment) }
        }
    }

    // MARK: Pausing, notes, deleting

    func togglePause() async {
        guard let content = state.value else { return }
        let today = content.today
        let isPaused = content.isPaused
        await change("Lumen couldn't save that. Nothing has changed.") { habit in
            if isPaused { habit.resume(on: today) } else { habit.pause(from: today) }
        }
    }

    var canAddNote: Bool { !trimmedNote.isEmpty }
    private var trimmedNote: String { noteDraft.trimmingCharacters(in: .whitespacesAndNewlines) }

    func addNote() async {
        guard canAddNote, let today = state.value?.today else { return }
        let note = HabitNote(day: today, writtenAt: time.now, text: trimmedNote)
        if await change("Your note is still in the box. Lumen couldn't save it.", { $0.addNote(note) }) {
            noteDraft = ""
        }
    }

    func deleteNote(_ id: HabitNote.ID) async {
        await change("Lumen couldn't delete that note.") { $0.removeNote(id) }
    }

    @discardableResult
    func delete() async -> Bool {
        do {
            try await repository.delete(habitID)
            return true
        } catch {
            notice = Notice("Lumen couldn't delete it. Everything is still here.")
            return false
        }
    }

    func dismissNotice() {
        notice = nil
    }

    @discardableResult
    private func change(_ failure: String, _ edit: @escaping @Sendable (inout Habit) -> Void) async -> Bool {
        do {
            try await repository.update(habitID, edit)
            await load()
            return true
        } catch {
            notice = Notice(failure)
            return false
        }
    }
}
