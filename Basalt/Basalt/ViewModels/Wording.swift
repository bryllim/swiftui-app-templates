import Foundation

/// Every sentence that is put together from numbers and dates.
enum Wording {
    // MARK: Lengths

    /// Keeps a number and its unit on one line.
    static let joiner = "\u{00A0}"

    /// `45 min`, `2 h`, `2 h 5 min`.
    static func duration(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return "\(rest)\(joiner)min" }
        return rest == 0 ? "\(hours)\(joiner)h" : "\(hours)\(joiner)h \(rest)\(joiner)min"
    }

    /// The same for VoiceOver: `2 hours 5 minutes`.
    static func spokenDuration(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        let parts = [hours > 0 ? plural(hours, "hour") : nil, rest > 0 || hours == 0 ? plural(rest, "minute") : nil]
        return parts.compactMap { $0 }.joined(separator: " ")
    }

    static func plural(_ count: Int, _ noun: String) -> String {
        "\(count) \(noun)\(count == 1 ? "" : "s")"
    }

    /// `25:00`, `3:03`. Counts down through every second, so a fresh session shows its full length first.
    static func countdown(_ seconds: TimeInterval) -> String {
        let whole = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    // MARK: Home

    static func today(minutes: Int, aim: Int) -> String {
        guard minutes > 0 else { return aim > 0 ? "\(duration(aim)) to go today" : "Nothing yet today" }
        guard aim > 0 else { return "today" }
        return minutes >= aim ? "today, past your \(duration(aim))" : "of \(duration(aim)) today"
    }

    static func finished(minutes: Int, project: String, isFull: Bool) -> String {
        isFull ? "\(plural(minutes, "minute")) on \(project)" : "\(plural(minutes, "minute")) on \(project), ended early"
    }

    static func reminder(isRest: Bool, minutes: Int, project: String) -> (title: String, body: String) {
        isRest ? ("The break is over", "The sand is smooth again.") : ("\(plural(minutes, "minute")) done", "\(project) has a new stone in the garden.")
    }

    /// `45 min of 1 h`, `1 h a day`, `No aim`.
    static func aim(minutes: Int, aim: Int) -> String {
        guard minutes > 0 else { return aim > 0 ? "\(duration(aim)) a day" : "No daily aim" }
        return aim > 0 ? "\(duration(minutes)) of \(duration(aim)) today" : "\(duration(minutes)) today"
    }

    static func spokenAim(minutes: Int, aim: Int) -> String {
        let given = minutes > 0 ? "\(spokenDuration(minutes)) today" : "Nothing yet today"
        return aim > 0 ? "\(given), the aim is \(spokenDuration(aim))" : given
    }

    // MARK: Days and hours

    /// `Today`, `Yesterday`, `Thursday`, and further back `Thu 12 Mar`.
    static func day(_ day: Day, today: Day, locale: Locale = .current) -> String {
        switch today - day {
        case 0: return "Today"
        case 1: return "Yesterday"
        case 2..<7: return format(day, "EEEE", locale)
        default: return format(day, day.year == today.year ? "EEEdMMM" : "EEEdMMMy", locale)
        }
    }

    /// Days in a row without a session: `Sat 7 and Sun 8 Mar`, `Mon 2 to Sun 8 Mar`.
    static func gap(from first: Day, to last: Day, locale: Locale = .current) -> String {
        if first == last { return format(first, "EEEdMMM", locale) }
        return "\(format(first, first.month == last.month ? "EEEd" : "EEEdMMM", locale)) \(last - first == 1 ? "and" : "to") \(format(last, "EEEdMMM", locale))"
    }

    static func weekday(_ weekday: Int, locale: Locale = .current) -> String {
        // 5 January 1970 was a Monday.
        format(Day(number: 4 + weekday), "EEEE", locale)
    }

    static func time(_ moment: Date, timeZone: TimeZone, locale: Locale = .current) -> String {
        lowered(moment.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: timeZone)))
    }

    /// `9 am`, or `09` where people use a 24-hour clock.
    static func hour(_ hour: Int, locale: Locale = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = .gmt
        formatter.setLocalizedDateFormatFromTemplate("j")
        return lowered(formatter.string(from: Date(timeIntervalSince1970: Double(hour % 24) * 3_600)))
    }

    private static func lowered(_ time: String) -> String {
        time.replacingOccurrences(of: "AM", with: "am").replacingOccurrences(of: "PM", with: "pm")
    }

    static func hours(from first: Int, count: Int, locale: Locale = .current) -> String {
        "\(hour(first, locale: locale)) to \(hour(first + count, locale: locale))"
    }

    private static func format(_ day: Day, _ template: String, _ locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = .gmt
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: Date(timeIntervalSince1970: Double(day.number) * 86_400))
    }

    // MARK: Garden

    /// What VoiceOver says for a stone in the garden.
    static func stone(_ stone: GardenStone, timeZone: TimeZone) -> String {
        let session = stone.session
        let parts = [stone.project.name, spokenDuration(session.minutes), "at \(time(session.startedAt, timeZone: timeZone))",
                     session.isFull ? nil : "ended early", session.note.isEmpty ? nil : session.note]
        return parts.compactMap { $0 }.joined(separator: ", ")
    }

    static func sessions(_ count: Int, minutes: Int) -> String { "\(duration(minutes)) in \(plural(count, "session"))" }

    // MARK: Settings

    static func longRest(every: Int) -> String { every == 0 ? "Never" : plural(every, "session") }

    static func ending(_ ending: Ending) -> String {
        switch ending {
        case .sound: "Sound"
        case .haptic: "Haptic"
        case .both: "Both"
        case .quiet: "Neither"
        }
    }

    static func appearance(_ choice: AppearanceChoice) -> String {
        switch choice {
        case .system: "Same as the phone"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}
