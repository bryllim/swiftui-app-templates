import Foundation

enum Weekday: Int, CaseIterable, Codable, Sendable, Identifiable, Comparable {
    case monday = 1, tuesday, wednesday, thursday, friday, saturday, sunday

    var id: Int { rawValue }

    static func < (lhs: Weekday, rhs: Weekday) -> Bool { lhs.rawValue < rhs.rawValue }

    /// All seven days in reading order for a week that begins on `first`.
    static func week(startingOn first: Weekday) -> [Weekday] {
        let all = allCases
        return (0..<7).map { all[(first.rawValue - 1 + $0) % 7] }
    }
}

/// When a habit asks for light.
enum Schedule: Hashable, Codable, Sendable {
    case daily
    case weekdays(Set<Weekday>)
    case timesPerWeek(Int)

    /// What a run is measured in. Changing unit starts a new count, because
    /// days and weeks cannot be added together.
    var unit: RunUnit {
        if case .timesPerWeek = self { return .weeks }
        return .days
    }

    /// Whether this exact date is asked for. Weekly targets never ask for a
    /// particular day, so they answer `false`.
    func asks(for day: Day) -> Bool {
        switch self {
        case .daily: true
        case .weekdays(let days): days.contains(day.weekday)
        case .timesPerWeek: false
        }
    }

    /// Collapses equivalent spellings so that comparing schedules is meaningful.
    var normalised: Schedule {
        switch self {
        case .weekdays(let days) where days.count == 7: .daily
        case .timesPerWeek(let times): .timesPerWeek(min(max(times, 1), 7))
        default: self
        }
    }

    var isValid: Bool {
        if case .weekdays(let days) = self { return !days.isEmpty }
        return true
    }
}

enum RunUnit: String, Codable, Sendable {
    case days, weeks
}

/// A schedule and the first day it applied. Habits keep every revision so that
/// loosening or tightening a schedule today never rewrites last month.
struct ScheduleRevision: Hashable, Codable, Sendable {
    var from: Day
    var schedule: Schedule
}
