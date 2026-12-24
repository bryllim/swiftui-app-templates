import Foundation

/// The words around the figure: what it is, the figure itself, and one plain line on pace.
/// Kept in one place so the tone stays even. Say what is true, then what happens next.
struct HomeStory: Hashable, Sendable {
    /// Set above the figure.
    let lead: String
    let amount: Money
    /// Set below it.
    let detail: String
    let isOver: Bool

    /// Where the month stands now.
    init(outlook: MonthOutlook, ahead: Money, money: MoneyFormat) {
        let left = outlook.leftThisMonth
        amount = left.magnitude
        isOver = left.isNegative
        guard !isOver else {
            lead = "\(outlook.month.name) is over by"
            detail = Self.overDetail(outlook)
            return
        }
        lead = "Left to spend"
        if outlook.leftToday.isNegative {
            let past = "Today is \(money.string(outlook.leftToday.magnitude)) past its share."
            detail = outlook.tomorrowShare.map { "\(past)\nTomorrow starts at \(money.string($0))." } ?? past
        } else {
            detail = "\(money.string(outlook.leftToday)) of it is for today.\n\(Self.pace(ahead, money: money))"
        }
    }

    /// Where the month stood at the end of an earlier day.
    init(day point: MonthSeries.Point, money: MoneyFormat) {
        let date = point.day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        isOver = point.level.isNegative
        amount = point.level.magnitude
        lead = isOver ? "Over on \(date)" : "Left on \(date)"
        let spent = switch point.spent {
        case .zero: "Nothing spent that day."
        case let back where back.isNegative: "\(money.string(back.magnitude)) came back that day."
        default: "\(money.string(point.spent)) spent that day."
        }
        detail = isOver ? spent : "\(spent)\n\(Self.pace(point.ahead, money: money))"
    }

    private static func pace(_ ahead: Money, money: MoneyFormat) -> String {
        guard ahead != .zero else { return "Exactly on plan." }
        return "\(money.string(ahead.magnitude)) \(ahead.isNegative ? "behind" : "ahead of") plan."
    }

    private static func overDetail(_ outlook: MonthOutlook) -> String {
        let nextName = outlook.month.adding(months: 1).name
        let days = outlook.daysLeft
        let wait = days == 1 ? "\(nextName) starts tomorrow." : "\(nextName) starts in \(days) days."
        if outlook.everydayPool.isNegative {
            return "Bills and savings add up to more than came in.\n\(wait)"
        }
        return "More went out than \(outlook.month.name) had.\n\(wait)"
    }
}
