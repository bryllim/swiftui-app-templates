import Foundation

struct Pause: Hashable, Codable, Sendable {
    var from: Day
    /// The first day the habit is active again. `nil` while still paused.
    var until: Day?

    func covers(_ day: Day) -> Bool {
        day >= from && (until.map { day < $0 } ?? true)
    }
}

struct HabitNote: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    var day: Day
    var writtenAt: Date
    var text: String

    init(id: UUID = UUID(), day: Day, writtenAt: Date, text: String) {
        self.id = id
        self.day = day
        self.writtenAt = writtenAt
        self.text = text
    }
}

struct Habit: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    var name: String
    var part: DayPart
    /// `nil` for habits that are simply done or not.
    private(set) var goal: Goal?
    private(set) var startedOn: Day
    /// Oldest first; the first revision always begins on `startedOn`.
    private(set) var revisions: [ScheduleRevision]
    private(set) var pauses: [Pause]
    /// The days this habit was lit, and the moment each was lit.
    private(set) var lightings: [Day: Date]
    /// How much was done on each day, for habits with a goal.
    private(set) var amounts: [Day: Int]
    /// Newest first.
    private(set) var notes: [HabitNote]

    init(id: UUID = UUID(), name: String, part: DayPart, goal: Goal? = nil, schedule: Schedule, startedOn: Day) {
        self.id = id
        self.name = name
        self.part = part
        self.goal = goal
        self.startedOn = startedOn
        revisions = [ScheduleRevision(from: startedOn, schedule: schedule.normalised)]
        pauses = []
        lightings = [:]
        amounts = [:]
        notes = []
    }

    // MARK: Schedule

    var schedule: Schedule { revisions.last?.schedule ?? .daily }

    /// The schedule in force on a date. Dates before the habit began use its first schedule.
    func schedule(on day: Day) -> Schedule {
        revisions.last { $0.from <= day }?.schedule ?? revisions.first?.schedule ?? .daily
    }

    mutating func reschedule(to schedule: Schedule, from day: Day) {
        let schedule = schedule.normalised
        guard schedule.isValid, schedule != self.schedule else { return }
        // A second change on the same day replaces the first: only the choice
        // that stood at the end of the day should count.
        revisions.removeAll { $0.from >= day }
        if revisions.last?.schedule != schedule {
            revisions.append(ScheduleRevision(from: revisions.isEmpty ? startedOn : day, schedule: schedule))
        }
    }

    // MARK: Lighting

    func isLit(on day: Day) -> Bool { lightings[day] != nil }

    mutating func light(on day: Day, at moment: Date) {
        lightings[day] = moment
        if let goal { amounts[day] = max(amounts[day] ?? 0, goal.amount) }
        begin(noLaterThan: day)
    }

    mutating func putOut(on day: Day) {
        lightings[day] = nil
        amounts[day] = nil
    }

    // MARK: Amounts

    func amount(on day: Day) -> Int { amounts[day] ?? 0 }

    /// 0 to 1. A day that was lit stays full even if the goal has been raised since.
    func progress(on day: Day) -> Double {
        if isLit(on: day) { return 1 }
        guard let goal else { return 0 }
        return min(Double(amount(on: day)) / Double(goal.amount), 1)
    }

    /// Changes what counts as done. Days already lit stay lit, and today's amount is judged afresh.
    mutating func setGoal(_ goal: Goal?, on day: Day, at moment: Date) {
        guard goal != self.goal else { return }
        self.goal = goal
        if let goal, amount(on: day) >= goal.amount, !isLit(on: day) { light(on: day, at: moment) }
    }

    /// Records how much was done. Reaching the goal lights the day; falling short puts it out.
    mutating func setAmount(_ amount: Int, on day: Day, at moment: Date) {
        guard let goal else { return }
        let amount = max(amount, 0)
        if amount >= goal.amount {
            if !isLit(on: day) { light(on: day, at: moment) }
        } else {
            lightings[day] = nil
        }
        amounts[day] = amount == 0 ? nil : amount
        begin(noLaterThan: day)
    }

    private mutating func begin(noLaterThan day: Day) {
        // Flying west after creating a habit can make "today" earlier than the
        // day it began. The habit simply began earlier, then.
        if day < startedOn {
            startedOn = day
            if !revisions.isEmpty { revisions[0].from = day }
        }
    }

    // MARK: Pausing

    func isPaused(on day: Day) -> Bool {
        pauses.contains { $0.covers(day) }
    }

    /// The pause that has no end yet, if there is one.
    var openPause: Pause? { pauses.last { $0.until == nil } }

    mutating func pause(from day: Day) {
        guard openPause == nil else { return }
        pauses.append(Pause(from: day, until: nil))
    }

    mutating func resume(on day: Day) {
        guard let index = pauses.lastIndex(where: { $0.until == nil }) else { return }
        if pauses[index].from >= day {
            pauses.remove(at: index)
        } else {
            pauses[index].until = day
        }
    }

    // MARK: Notes

    mutating func addNote(_ note: HabitNote) {
        notes.insert(note, at: 0)
        notes.sort { $0.writtenAt > $1.writtenAt }
    }

    mutating func removeNote(_ id: HabitNote.ID) {
        notes.removeAll { $0.id == id }
    }
}
