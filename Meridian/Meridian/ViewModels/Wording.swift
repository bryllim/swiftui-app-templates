import Foundation

/// A time of day in two parts, so that am and pm can be set smaller. `half` is empty on a 24-hour clock.
struct ClockText: Hashable, Sendable {
    var digits: String
    var half: String

    var spoken: String { half.isEmpty ? digits : "\(digits) \(half)" }
}

/// Every phrase built from data, in one place, the way the settings ask for it.
struct Wording: Hashable, Sendable {
    /// Whether to write 18:05 instead of 6:05 pm.
    var isTwentyFour = false
    var units = Settings.Units.kilometres

    init() {}

    init(_ settings: Settings, locale: Locale = .autoupdatingCurrent) {
        units = settings.units
        isTwentyFour = switch settings.clock {
        case .system: locale.hourCycle == .zeroToTwentyThree || locale.hourCycle == .oneToTwentyFour
        case .twelve: false
        case .twentyFour: true
        }
    }

    // MARK: Clock and distance

    func time(_ moment: Moment) -> ClockText { time(moment.date, in: moment.zone) }

    func time(_ date: Date, in zone: TimeZone) -> ClockText {
        let seconds = Int(date.timeIntervalSince1970.rounded(.down)) + zone.secondsFromGMT(for: date)
        let minutes = ((seconds / 60) % 1_440 + 1_440) % 1_440, hour = minutes / 60, minute = minutes % 60
        if isTwentyFour { return ClockText(digits: String(format: "%02d:%02d", hour, minute), half: "") }
        return ClockText(digits: String(format: "%d:%02d", hour % 12 == 0 ? 12 : hour % 12, minute), half: hour < 12 ? "am" : "pm")
    }

    /// An hour on a ruler: `6 pm`, or `18`.
    func hour(_ hour: Int) -> String {
        isTwentyFour ? String(format: "%02d", hour) : "\(hour % 12 == 0 ? 12 : hour % 12) \(hour < 12 ? "am" : "pm")"
    }

    func distance(_ kilometres: Double) -> String { "\(figure(kilometres)) \(unit)" }
    /// The number alone, for where it is set large.
    func figure(_ kilometres: Double) -> String { Int((units == .miles ? kilometres / 1.609344 : kilometres).rounded()).formatted() }
    var unit: String { units == .miles ? "mi" : "km" }

    // MARK: Dates

    static func weekday(_ day: Day) -> String { format(day, .dateTime.weekday(.wide)) }
    static func shortWeekday(_ day: Day) -> String { format(day, .dateTime.weekday(.abbreviated)) }
    static func month(_ day: Day) -> String { format(day, .dateTime.month(.wide)) }
    static func shortMonth(_ day: Day) -> String { format(day, .dateTime.month(.abbreviated)) }
    static func date(_ day: Day) -> String { format(day, .dateTime.day().month(.wide)) }
    /// `Tuesday, 6 January`, in the order the reader's language has it.
    static func longDate(_ day: Day) -> String { format(day, .dateTime.weekday(.wide).day().month(.wide)) }
    static func shortDate(_ day: Day) -> String { format(day, .dateTime.weekday(.abbreviated).day().month(.abbreviated)) }

    /// "today", "tomorrow", or the date.
    static func relative(_ day: Day, to today: Day) -> String {
        switch day - today {
        case 0: "Today"
        case 1: "Tomorrow"
        case -1: "Yesterday"
        default: shortDate(day)
        }
    }

    private static func format(_ day: Day, _ style: Date.FormatStyle) -> String {
        var style = style
        style.timeZone = .gmt
        return day.noon.formatted(style)
    }

    static func plural(_ count: Int, _ word: String) -> String { count == 1 ? "1 \(word)" : "\(count) \(word)s" }

    /// `13 h 45 min`, `40 min`, `2 h`.
    static func duration(_ seconds: TimeInterval) -> String { duration(minutes: Int((seconds / 60).rounded())) }

    static func duration(minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    /// The same in full, for a sentence: `9 hours`, `5 hours 30 minutes`.
    static func longDuration(minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        return [hours > 0 ? plural(hours, "hour") : nil, rest > 0 || hours == 0 ? plural(rest, "minute") : nil].compactMap { $0 }.joined(separator: " ")
    }

    // MARK: Trips

    /// What crossing a time zone does to the traveller's own clock.
    func clockChange(_ item: TripItem) -> String {
        let way = item.clockChange > 0 ? "forward" : "back", city = Atlas.place(item.from)?.city ?? ""
        return "Your clock goes \(way) \(Self.longDuration(minutes: abs(item.clockChange) / 60)). It is \(time(item.end.date, in: item.start.zone).spoken) in \(city)."
    }

    func note(_ problem: PlanNote.Problem) -> String {
        switch problem {
        case .overlap(let other, let minutes): "Starts \(Self.duration(minutes: minutes)) before “\(other)” ends"
        case .shortChange(let minutes, let needed): "\(minutes) min to change, allow \(needed)"
        case .gap(let from, let to, let kilometres): "Nothing gets you from \(from) to \(to), \(distance(Double(kilometres)))"
        case .backwards: "Ends before it starts"
        }
    }

    /// The quiet line under an item's title.
    static func detail(_ item: TripItem) -> String {
        switch item.kind {
        case .flight, .train:
            let from = Atlas.place(item.from)?.shortName ?? "", to = Atlas.place(item.to)?.shortName ?? ""
            return "\(from) to \(to), \(duration(item.duration))"
        case .stay:
            return "Check in, \(plural(max(item.end.day - item.start.day, 1), "night"))"
        case .place, .reservation:
            return duration(item.duration)
        }
    }

    static func kind(_ kind: TripItem.Kind) -> String {
        switch kind {
        case .flight: "Flight"
        case .train: "Train"
        case .stay: "Stay"
        case .place: "Place"
        case .reservation: "Reservation"
        }
    }

    /// `6–13 January`, or `January 6 – 13` where that is the order. The year is added when it is not this one.
    static func span(_ first: Day, _ last: Day, today: Day, locale: Locale = .autoupdatingCurrent) -> String {
        let isThisYear = last.civil.year == today.civil.year
        guard first < last else {
            var style = isThisYear ? Date.FormatStyle.dateTime.day().month(.wide) : .dateTime.day().month(.wide).year()
            (style.timeZone, style.locale) = (.gmt, locale)
            return first.noon.formatted(style)
        }
        let style = Date.IntervalFormatStyle(locale: locale, timeZone: .gmt).day().month(.wide)
        return (first.noon..<last.noon).formatted(isThisYear ? style : style.year())
    }

    /// Where a trip stands, in a few words.
    static func phase(_ phase: TripPhase) -> String {
        switch phase {
        case .unplanned: "No dates yet"
        case .ahead(let days): days == 1 ? "Tomorrow" : "In \(days) days"
        case .underWay(let day, let total): "Day \(day) of \(total)"
        case .over(let days): days == 0 ? "Ended today" : (days == 1 ? "Ended yesterday" : "\(days) days ago")
        }
    }

    // MARK: Money

    static func money(_ money: Money, locale: Locale = .autoupdatingCurrent) -> String {
        money.decimal.formatted(.currency(code: money.currency).precision(.fractionLength(Currency.digits(money.currency))).locale(locale))
    }
}
