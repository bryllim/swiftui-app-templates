import Foundation

/// Every sentence that is put together from numbers, in one place.
enum Wording {
    static func plural(_ count: Int, _ one: String, _ many: String? = nil) -> String {
        "\(count) \(count == 1 ? one : many ?? one + "s")"
    }

    /// "About 4 minutes". Never less than one, and in fives once it is long enough for nobody to mind.
    static func time(answers: Int, secondsEach: Double) -> String {
        let minutes = max(1, Int((Double(answers) * secondsEach / 60).rounded()))
        let shown = minutes < 20 ? minutes : Int((Double(minutes) / 5).rounded()) * 5
        return "About \(plural(shown, "minute"))"
    }

    /// What is printed under an answer: "10 min", "5 days", "3 months".
    static func wait(_ wait: Scheduler.Wait) -> String {
        switch wait {
        case .minutes(let minutes): "\(max(1, minutes)) min"
        case .days(let days) where days < 30: plural(days, "day")
        case .days(let days) where days < 360: plural(Int((Double(days) / 30.4).rounded()), "month")
        case .days: "1 year"
        }
    }

    static func grade(_ grade: Grade) -> String {
        switch grade {
        case .again: "Again"
        case .hard: "Hard"
        case .good: "Good"
        case .easy: "Easy"
        }
    }

    /// "tomorrow", "in 3 days".
    static func soon(_ days: Int) -> String {
        days <= 0 ? "today" : days == 1 ? "tomorrow" : "in \(days) days"
    }

    /// "Due today", "Tomorrow", "In 3 days", "In 2 months".
    static func due(_ days: Int) -> String {
        guard days > 1 else { return days == 1 ? "Tomorrow" : "Due today" }
        return "In \(wait(.days(days)))"
    }

    static func filter(_ filter: CardFilter) -> String {
        switch filter {
        case .all: "All"
        case .new: "New"
        case .learning: "Learning"
        case .known: "Known"
        case .difficult: "Difficult"
        }
    }

    static func mode(_ mode: StudyMode) -> (name: String, detail: String) {
        switch mode {
        case .recall: ("Recall", "See the word, remember what it means, then look.")
        case .choose: ("Choose", "See the word and pick its meaning out of four.")
        case .type: ("Type", "See the meaning and write the word.")
        case .listen: ("Listen", "Hear the word without seeing it.")
        }
    }

    static func cut(_ cut: StoneChoice.Cut) -> String { cut.rawValue.capitalized }
    static func body(_ body: StoneChoice.Body) -> String { body.rawValue.capitalized }

    static func appearance(_ choice: AppearanceChoice) -> String {
        choice == .system ? "Automatic" : choice.rawValue.capitalized
    }

    /// "4 am", "Midnight".
    static func hour(_ hour: Int) -> String { hour == 0 ? "Midnight" : "\(hour) am" }

    /// "Answered 8 times, forgotten once. Due today.", and then "Due tomorrow" or "Next in 28 days".
    static func history(_ card: Card, today: Day, clock: DayClock) -> String {
        guard card.answers > 0 else { return "Not answered yet." }
        func times(_ count: Int) -> String { count == 1 ? "once" : count == 2 ? "twice" : "\(count) times" }
        let forgotten = card.lapses == 0 ? "never forgotten" : "forgotten \(times(card.lapses))"
        let days = (card.dueDay(clock: clock) ?? today) - today
        let next = days > 1 ? "Next in \(wait(.days(days)))" : "Due \(soon(days))"
        return "Answered \(times(card.answers)), \(forgotten). \(next)."
    }

    /// "4 minutes", "Under a minute", "Nothing".
    static func minutes(_ minutes: Double) -> String {
        minutes <= 0 ? "Nothing" : minutes < 1 ? "Under a minute" : plural(Int(minutes.rounded()), "minute")
    }

    /// "Thursday 24 December".
    static func dayAndDate(_ day: Day) -> String { "\(weekday(day)) \(date(day))" }

    /// "24 December".
    static func date(_ day: Day) -> String {
        let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        return "\(day.dayOfMonth) \(months[day.month - 1])"
    }

    /// What came of a typed or chosen answer.
    static func verdict(_ verdict: AnswerCheck.Verdict) -> String {
        switch verdict {
        case .exact: "Right"
        case .accents: "Right, apart from the accents"
        case .nearly: "Nearly"
        case .wrong: "Not that one"
        }
    }

    enum Length { case short, medium, long }

    /// "T", "Thu" or "Thursday".
    static func weekday(_ day: Day, _ length: Length = .long) -> String {
        let name = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][day.weekday.rawValue - 1]
        return switch length {
        case .short: String(name.prefix(1))
        case .medium: String(name.prefix(3))
        case .long: name
        }
    }

    /// "Today, 18. Friday, 2." for the days that have anything to say, or nothing when none do.
    static func days(_ said: [String?], from first: Day) -> String? {
        let parts = said.enumerated().compactMap { index, words in
            words.map { "\(index == 0 ? "Today" : index == 1 ? "Tomorrow" : weekday(first + index)), \($0)" }
        }
        return parts.isEmpty ? nil : parts.joined(separator: ". ")
    }
}
