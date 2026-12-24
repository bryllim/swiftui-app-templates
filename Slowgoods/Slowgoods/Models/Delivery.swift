import Foundation

enum DeliveryMethod: String, Codable, Sendable, CaseIterable, Identifiable {
    case standard, express, collect

    var id: String { rawValue }

    var name: String {
        switch self {
        case .standard: "Standard"
        case .express: "Express"
        case .collect: "Collect"
        }
    }

    var price: Money {
        switch self {
        case .standard: Money(major: 4, 90)
        case .express: Money(major: 12)
        case .collect: .zero
        }
    }

    /// Only standard delivery goes free over the threshold.
    var canBeFree: Bool { self == .standard }

    /// Working days from ordering to arriving.
    var workingDays: ClosedRange<Int> {
        switch self {
        case .standard: 4...6
        case .express: 2...2
        case .collect: 1...1
        }
    }

    /// The days it could arrive if ordered now.
    func arrival(from date: Date, calendar: Calendar = .current) -> ClosedRange<Date> {
        let first = WorkingDays.adding(workingDays.lowerBound, to: date, calendar: calendar)
        let last = WorkingDays.adding(workingDays.upperBound, to: date, calendar: calendar)
        return first...max(first, last)
    }
}

/// Monday to Friday. Public holidays differ by country and are left to the shop's back end.
enum WorkingDays {
    /// Steps by calendar day and never by 86,400 seconds, so clock changes cannot shift the result.
    static func adding(_ days: Int, to date: Date, calendar: Calendar) -> Date {
        var remaining = days
        var day = date
        while remaining > 0 {
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return day }
            day = next
            if !calendar.isDateInWeekend(day) { remaining -= 1 }
        }
        return day
    }
}
