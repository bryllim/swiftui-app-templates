import Foundation

/// Something that happened to the money: spent, came back, or came in.
struct Transaction: Identifiable, Hashable, Codable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case expense, refund, income
    }

    var id = UUID()
    var kind: Kind
    /// Always positive. `kind` says which way it moved.
    var amount: Money
    var categoryID: UUID?
    var note: String
    var day: Day
    /// Breaks ties within a day, newest first.
    var createdAt: Date
    /// Set when this paid a bill, which was already accounted for in the plan.
    var billID: UUID?

    /// What this adds to spending: refunds take away, income does not count.
    var spending: Money {
        switch kind {
        case .expense: amount
        case .refund: -amount
        case .income: .zero
        }
    }

    /// Day-to-day spending, the part the daily number is about.
    var isEveryday: Bool { billID == nil && kind != .income }
}

/// A spending category with a monthly limit held in the month's plan.
struct Category: Identifiable, Hashable, Codable, Sendable {
    var id = UUID()
    var name: String
    /// Name of an icon in the design system's set.
    var symbol: String

    /// Always present, so a removed category's spending has somewhere to go.
    static let otherID = UUID(uuid: (0x9E, 0xA7, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, 0xFF))
    static let other = Category(id: otherID, name: "Everything else", symbol: "other")
    /// More than this and the budget arc stops being readable.
    static let maximumCount = 10

    var isOther: Bool { id == Self.otherID }
}

/// A fixed cost that comes round every month.
struct Bill: Identifiable, Hashable, Codable, Sendable {
    var id = UUID()
    var name: String
    var amount: Money
    /// 1 to 31. Shorter months use their last day.
    var dueDay: Int
}

/// A savings goal, shown as a pearl that grows.
struct Goal: Identifiable, Hashable, Codable, Sendable {
    /// Money put in (positive) or taken out (negative).
    struct Movement: Identifiable, Hashable, Codable, Sendable {
        var id = UUID()
        var amount: Money
        var day: Day
    }

    var id = UUID()
    var name: String
    var target: Money
    var movements: [Movement] = []

    var saved: Money { movements.total(\.amount) }
    var progress: Double { min(max(saved.fraction(of: target), 0), 1) }
    var isReached: Bool { target.minor > 0 && saved >= target }
}

/// What one month was meant to look like. Editing this month leaves earlier plans as they were.
struct MonthPlan: Hashable, Codable, Sendable {
    var month: MonthKey
    /// Take-home money expected over the month.
    var income: Money = .zero
    /// Kept back for savings goals before anything is called spendable.
    var setAside: Money = .zero
    var limits: [UUID: Money] = [:]
}
