import Foundation

/// What one date looks like for one habit.
enum DayMark: Hashable, Sendable {
    /// It was done.
    case lit
    /// Asked for, not done, and over.
    case missed
    /// Asked for today and still possible.
    case open
    /// Nothing was asked of this date.
    case rest
    /// Any day will do: a "times a week" habit that was not done on this one.
    case free
    case paused
    /// Outside the habit's life: before it began, or still to come.
    case outside
}

struct Run: Hashable, Sendable {
    var length: Int
    var unit: RunUnit

    static func days(_ length: Int) -> Run { Run(length: length, unit: .days) }
    static func weeks(_ length: Int) -> Run { Run(length: length, unit: .weeks) }
}

struct WeekProgress: Hashable, Sendable {
    var done: Int
    var target: Int
    var isMet: Bool { done >= target }
}

/// How often something was done over a stretch of days.
struct Tally: Hashable, Sendable {
    var done: Int
    /// Nil when no particular days were asked for.
    var asked: Int?
    /// Done for each time asked, or simply the count when nothing was.
    var rate: Double { asked.map { $0 == 0 ? 0 : Double(done) / Double($0) } ?? Double(done) }
}

/// Reads a habit's record as of a given day.
///
/// The rules, in the order a user would ask about them:
/// - A run counts the days that were asked for and lit. Days that were not asked
///   for neither add to it nor end it, even if the habit was lit anyway.
/// - Today never ends a run while it can still be lit.
/// - Paused days are skipped. Lighting a habit during a pause still counts.
/// - "N times a week" runs are counted in weeks. The current week cannot end a run,
///   and a week that was cut short (by starting, pausing or rescheduling part-way)
///   counts if the target was met and is skipped if it was not.
/// - Every date is judged by the schedule in force on that date.
struct HabitHistory: Sendable {
    let habit: Habit
    let today: Day
    let firstWeekday: Weekday

    init(_ habit: Habit, today: Day, firstWeekday: Weekday) {
        self.habit = habit
        self.today = today
        self.firstWeekday = firstWeekday
    }

    // MARK: Single dates

    func mark(on day: Day) -> DayMark {
        if habit.isLit(on: day) { return .lit }
        if day < habit.startedOn || day > today { return .outside }
        if habit.isPaused(on: day) { return .paused }
        let schedule = habit.schedule(on: day)
        guard schedule.asks(for: day) else { return schedule.unit == .weeks ? .free : .rest }
        return day == today ? .open : .missed
    }

    var totalLit: Int { habit.lightings.count }

    // MARK: Weeks

    /// Progress through the week containing `day`, for "N times a week" habits.
    func weekProgress(containing day: Day) -> WeekProgress? {
        guard case .timesPerWeek(let target) = habit.schedule(on: day) else { return nil }
        let start = day.startOfWeek(firstWeekday)
        let done = (0..<7).count { habit.isLit(on: start + $0) }
        return WeekProgress(done: done, target: target)
    }

    /// How much of what a week asked for was done, 0 to 1. Nil when it asked for nothing.
    func brightness(ofWeekFrom start: Day) -> Double? {
        let days = (0..<7).map { start + $0 }.filter { ![.outside, .paused].contains(mark(on: $0)) }
        guard let last = days.last else { return nil }
        if case .timesPerWeek(let target) = habit.schedule(on: last) {
            // Part of a week is only asked for its share of the target.
            let expected = days.count == 7 ? target : target * days.count / 7
            let done = days.count { habit.isLit(on: $0) }
            return expected == 0 && done == 0 ? nil : min(Double(done) / Double(max(expected, 1)), 1)
        }
        // Today only counts once something has been done, or every morning would look like a setback.
        let asked = days.filter { [.lit, .missed].contains(mark(on: $0)) || habit.progress(on: $0) > 0 }
        guard !asked.isEmpty else { return nil }
        return asked.reduce(0) { $0 + habit.progress(on: $1) } / Double(asked.count)
    }

    /// Nil if the habit was not going for all of it.
    func tally(from start: Day, days count: Int) -> Tally? {
        guard start >= habit.startedOn else { return nil }
        let marks = (0..<count).map { mark(on: start + $0) }
        let done = marks.count { $0 == .lit }
        if habit.schedule.unit == .weeks { return Tally(done: done, asked: nil) }
        return Tally(done: done, asked: done + marks.count { $0 == .missed })
    }

    // MARK: Runs

    var currentRun: Run { runs.current }

    /// Both runs, in one pass over the habit's life.
    var runs: (current: Run, best: Run) {
        let unit = habit.schedule.unit
        var length = 0
        var best = 0
        var previousUnit: RunUnit?

        for outcome in outcomes() {
            if outcome.unit != previousUnit { length = 0 }
            previousUnit = outcome.unit
            switch outcome.result {
            case .kept: length += 1
            case .broken: length = 0
            case .skipped: break
            }
            if outcome.unit == unit { best = max(best, length) }
        }
        let current = previousUnit == unit ? length : 0
        return (Run(length: current, unit: unit), Run(length: best, unit: unit))
    }

    private enum Result { case kept, broken, skipped }
    private struct Outcome { var unit: RunUnit; var result: Result }

    /// Flying west can put the newest lit habit a day or two ahead of the local date.
    /// Reading up to that habit keeps a run from appearing to shrink mid-flight.
    private var lastDay: Day {
        let newest = habit.lightings.keys.max() ?? today
        return min(max(today, newest), today + 2)
    }

    private func outcomes() -> [Outcome] {
        guard habit.startedOn <= lastDay else { return [] }
        var result: [Outcome] = []
        var day = habit.startedOn
        while day <= lastDay {
            if habit.schedule(on: day).unit == .weeks {
                let nextWeek = day.startOfWeek(firstWeekday) + 7
                var end = day
                while end + 1 < nextWeek, habit.schedule(on: end + 1).unit == .weeks { end = end + 1 }
                result.append(weekOutcome(from: day, through: end))
                day = end + 1
            } else {
                result.append(dayOutcome(on: day))
                day = day + 1
            }
        }
        return result
    }

    private func dayOutcome(on day: Day) -> Outcome {
        guard habit.schedule(on: day).asks(for: day) else { return Outcome(unit: .days, result: .skipped) }
        if habit.isLit(on: day) { return Outcome(unit: .days, result: .kept) }
        let isExcused = day >= today || habit.isPaused(on: day)
        return Outcome(unit: .days, result: isExcused ? .skipped : .broken)
    }

    private func weekOutcome(from start: Day, through end: Day) -> Outcome {
        let days = (0...(end - start)).map { start + $0 }
        // The target that stood when the week closed applies to all of it, and every
        // lit day of the week counts, including any from before a mid-week change.
        guard let progress = weekProgress(containing: end) else { return Outcome(unit: .weeks, result: .skipped) }
        if progress.isMet { return Outcome(unit: .weeks, result: .kept) }
        let isInProgress = end >= today
        let isCutShort = days.count < 7 || days.contains(where: habit.isPaused)
        return Outcome(unit: .weeks, result: isInProgress || isCutShort ? .skipped : .broken)
    }
}
