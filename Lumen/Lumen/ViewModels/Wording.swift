import Foundation

/// Turns dates, counts and schedules into the app's sentences. Kept apart from the
/// view models so the voice can be changed, or localised, in one place.
enum Wording {
    // MARK: Dates

    private static func style(_ base: Date.FormatStyle) -> Date.FormatStyle {
        var style = base
        // `Day` has no time zone; formatting must not introduce one.
        style.timeZone = .gmt
        style.calendar = Calendar(identifier: .gregorian)
        return style
    }

    private static func date(_ day: Day) -> Date {
        Date(timeIntervalSince1970: Double(day.number) * 86_400)
    }

    static func weekday(_ day: Day) -> String {
        date(day).formatted(style(.dateTime.weekday(.wide)))
    }

    static func dayAndMonth(_ day: Day) -> String {
        date(day).formatted(style(.dateTime.day().month(.wide)))
    }

    static func shortDate(_ day: Day) -> String {
        date(day).formatted(style(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
    }

    static func fullDate(_ day: Day) -> String {
        date(day).formatted(style(.dateTime.weekday(.wide).day().month(.wide)))
    }

    static func dayMonthYear(_ day: Day) -> String {
        date(day).formatted(style(.dateTime.day().month(.wide).year()))
    }

    static func month(_ day: Day) -> String {
        date(day).formatted(style(.dateTime.month(.wide)))
    }

    static func shortMonth(_ day: Day) -> String {
        date(day).formatted(style(.dateTime.month(.abbreviated)))
    }

    static func time(_ instant: Date, in timeZone: TimeZone) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = timeZone
        // Follows the phone's 12 or 24 hour clock; "am" is quieter than "AM" in a sentence.
        // The system puts a thin space before it, which all but closes up at large sizes.
        return instant.formatted(style).lowercased().replacingOccurrences(of: "\u{202F}", with: " ")
    }

    /// "Done at 9:14 pm", or when it was filled in, for a day recorded after the fact.
    static func lighting(_ moment: Date, on day: Day, clock: DayClock) -> String {
        let recorded = clock.day(at: moment)
        return recorded == day ? "Done at \(time(moment, in: clock.timeZone))" : "Done, marked on \(shortDate(recorded))"
    }

    /// "3 am" or "3:00", as the phone's clock would have it, and "midnight" for zero.
    static func hour(_ hour: Int) -> String {
        guard hour > 0 else { return "midnight" }
        let text = time(Date(timeIntervalSince1970: Double(hour) * 3_600), in: .gmt)
        return text.contains(where: \.isLetter) ? text.replacingOccurrences(of: ":00", with: "") : text
    }

    static func name(_ weekday: Weekday) -> String {
        // 5 January 1970 was a Monday.
        self.weekday(Day(1970, 1, 4 + weekday.rawValue))
    }

    static func initial(_ weekday: Weekday) -> String {
        date(Day(1970, 1, 4 + weekday.rawValue)).formatted(style(.dateTime.weekday(.narrow)))
    }

    private static func abbreviation(_ weekday: Weekday) -> String {
        date(Day(1970, 1, 4 + weekday.rawValue)).formatted(style(.dateTime.weekday(.abbreviated)))
    }

    // MARK: Counts

    static func spelled(_ count: Int) -> String {
        let words = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
        return words.indices.contains(count) ? words[count] : "\(count)"
    }

    static func capitalised(_ text: String) -> String {
        text.prefix(1).uppercased() + text.dropFirst()
    }

    static func plural(_ count: Int, _ singular: String, _ plural: String? = nil) -> String {
        "\(count) \(count == 1 ? singular : plural ?? singular + "s")"
    }

    /// "1 day", "3 weeks".
    static func length(_ run: Run) -> String { plural(run.length, run.unit == .days ? "day" : "week") }

    // MARK: Habits

    static func progress(lit: Int, due: Int) -> String {
        if due == 0 { return "Nothing due today" }
        return lit == due ? "All done" : "\(lit) of \(due) done"
    }

    /// The one line under a habit's name.
    static func caption(_ habit: Habit, history: HabitHistory, on day: Day) -> String {
        if let goal = habit.goal, !habit.isLit(on: day) {
            return "\(habit.amount(on: day)) of \(goal.amount) \(goal.unit)"
        }
        if let week = history.weekProgress(containing: day) { return "\(week.done) of \(week.target) this week" }
        return streak(history.currentRun)
    }

    static func streak(_ run: Run) -> String {
        switch run.length {
        case 0: "No streak yet"
        case 1: run.unit == .days ? "One day so far" : "One week so far"
        default: "\(length(run)) in a row"
        }
    }

    /// How often, and how much if it is counted: "Every day, 8 glasses".
    static func routine(_ habit: Habit, firstWeekday: Weekday) -> String {
        let often = schedule(habit.schedule, firstWeekday: firstWeekday)
        return habit.goal.map { "\(often), \($0.amount) \($0.unit)" } ?? often
    }

    static func schedule(_ schedule: Schedule, firstWeekday: Weekday) -> String {
        switch schedule {
        case .daily:
            return "Every day"
        case .weekdays(let days):
            let ordered = Weekday.week(startingOn: firstWeekday).filter(days.contains)
            if days == [.saturday, .sunday] { return "Weekends" }
            if days == [.monday, .tuesday, .wednesday, .thursday, .friday] { return "Weekdays" }
            if ordered.count == 1, let only = ordered.first { return "\(name(only))s" }
            return ordered.map(abbreviation).formatted(.list(type: .and))
        case .timesPerWeek(1):
            return "Once a week"
        case .timesPerWeek(2):
            return "Twice a week"
        case .timesPerWeek(let times):
            return "\(capitalised(spelled(times))) times a week"
        }
    }

    static func deletion(of name: String, days: Int) -> String {
        days == 0 ? "\(name) will be deleted. There's no undo."
            : "\(name) and its \(plural(days, "recorded day")) will be deleted. There's no undo."
    }

    /// One habit on one day: when it was done, how far it got, or why there is nothing to see.
    static func reading(of habit: Habit, history: HabitHistory, on day: Day, clock: DayClock) -> String {
        if let moment = habit.lightings[day] { return lighting(moment, on: day, clock: clock) }
        if let goal = habit.goal, habit.amount(on: day) > 0 { return "\(habit.amount(on: day)) of \(goal.amount) \(goal.unit)" }
        return mark(history.mark(on: day))
    }

    /// The last four weeks in a sentence, set against the four before them.
    static func trend(_ recent: Tally, before: Tally?) -> String {
        if recent.asked == 0 { return "Nothing was due in the last four weeks." }
        guard recent.done > 0 else { return "Not done in the last four weeks." }
        let isEvery = recent.asked == recent.done
        let start = isEvery ? "Done every time" : "Done \(times(recent))"
        guard let before else { return "\(start) in the last four weeks." }
        if isEvery, before.asked == before.done { return "Done every time in the last eight weeks." }
        let change = recent.rate > before.rate + 0.02 ? "up from" : recent.rate < before.rate - 0.02 ? "down from" : "much like"
        let past = before.done == 0 ? "none" : before.asked == before.done ? "every time" : count(before)
        return "\(start) in the last four weeks, \(change) \(past) in the four before."
    }

    private static func times(_ tally: Tally) -> String {
        tally.asked == nil && tally.done == 1 ? "once" : "\(count(tally)) times"
    }

    private static func count(_ tally: Tally) -> String {
        tally.asked.map { "\(tally.done) of \($0)" } ?? "\(tally.done)"
    }

    /// "23 days in a row, 33 at best. 141 in all since 22 October."
    static func record(current: Run, best: Run, total: Int, since start: Day) -> String {
        guard total > 0 else { return "Nothing recorded yet." }
        let run = switch (current.length, best.length) {
        case (0, 0): "No streak yet."
        case (0, _): "No streak now, \(length(best)) at best."
        case let (now, longest) where now == longest: "\(length(current)) in a row, the best yet."
        default: "\(length(current)) in a row, \(best.length) at best."
        }
        return "\(run) \(plural(total, "day")) in all since \(dayAndMonth(start))."
    }

    static func mark(_ mark: DayMark) -> String {
        switch mark {
        case .lit: "Done"
        case .missed: "Missed"
        case .open: "Still open"
        case .rest: "Day off"
        case .free: "Up to you"
        case .paused: "Paused"
        case .outside: "Not started"
        }
    }
}
