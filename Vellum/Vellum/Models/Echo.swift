import Foundation

/// An older entry that shares today's date, resurfacing.
struct Echo: Equatable, Sendable {
    enum Distance: Equatable, Sendable {
        case years(Int)
        case months(Int)
    }

    let entry: Entry
    let distance: Distance

    /// The same date in an earlier year if there is one, nearest first; otherwise the same day of
    /// an earlier month.
    ///
    /// Dates that don't exist this time round are not lost: what was written on the 29th of
    /// February, or on a 31st, comes back on the last day of a shorter month.
    static func find(on today: LocalDay, in entries: [Entry]) -> Echo? {
        let candidates = entries
            .filter { $0.day < today && falls($0.day, on: today) }
            .sorted(by: Entry.newestFirst)
        if let entry = candidates.first(where: { $0.day.month == today.month }) {
            return Echo(entry: entry, distance: .years(today.year - entry.day.year))
        }
        return candidates.first.map {
            Echo(entry: $0, distance: .months(today.yearMonth.id - $0.day.yearMonth.id))
        }
    }

    private static func falls(_ day: LocalDay, on today: LocalDay) -> Bool {
        if day.yearMonth == today.yearMonth { return false }
        if day.day == today.day { return true }
        return today.day == today.yearMonth.length && day.day > today.day
    }

    var ago: String {
        switch distance {
        case .years(1): "a year ago"
        case .years(let count): "\(count) years ago"
        case .months(1): "a month ago"
        case .months(let count): "\(count) months ago"
        }
    }
}
