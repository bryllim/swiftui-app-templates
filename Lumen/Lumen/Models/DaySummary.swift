import Foundation

/// All habits on one date, as the year draws it.
struct DaySummary: Hashable, Sendable, Identifiable {
    var day: Day
    var lit = 0
    /// Habits that asked for this date, plus any that were lit without being asked.
    var due = 0
    /// How much was done, counting a half-finished goal as half. One for each habit.
    private(set) var light = 0.0
    /// The average warmth of what was done, so a morning's work looks like morning light.
    private(set) var warmth = 0.5

    var id: Day { day }
    var isFull: Bool { due > 0 && lit == due }
    /// 0 to 1.
    var brightness: Double { due == 0 ? 0 : light / Double(due) }

    init(day: Day, histories: [HabitHistory]) {
        self.day = day
        var warm = 0.0
        for history in histories {
            switch history.mark(on: day) {
            case .lit:
                lit += 1
                due += 1
            case .missed, .open:
                due += 1
            case .rest, .free, .paused, .outside:
                continue
            }
            let progress = history.habit.progress(on: day)
            light += progress
            warm += progress * history.habit.part.warmth
        }
        if light > 0 { warmth = warm / light }
    }
}
