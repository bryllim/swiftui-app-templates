import Foundation

/// The believable household a first launch opens on. Dates are laid out relative to today,
/// so the current month always has a past, a present and bills still to come.
enum SeedLedger {
    /// How the month is going. Anything but `.steady` is reachable from a launch argument.
    enum Scenario: String, Sendable {
        case steady, tight, over
        /// The month is fine, but today went past its share.
        case todayOver
    }

    static func make(today: Day, scenario: Scenario = .steady) -> Ledger {
        var ledger = Ledger.blank()
        let month = today.monthKey
        let lastMonth = month.adding(months: -1)
        let monthBefore = month.adding(months: -2)

        ledger.bills = bills
        ledger.plans = [MonthPlan(month: monthBefore, income: Money(286_000), setAside: Money(30_000), limits: limits)]
        ledger.goals = goals(today: today)

        ledger.transactions = history(for: monthBefore, percent: 93, reversed: true)
            + history(for: lastMonth, percent: 117, reversed: true)
            + history(for: month, percent: 100, reversed: false).filter { $0.day < today }
            + entries(for: today)
        settle(&ledger, scenario: scenario, today: today)
        return ledger
    }

    // MARK: Bills and goals

    private static let bills: [Bill] = [
        Bill(name: "Rent", amount: Money(115_000), dueDay: 1),
        Bill(name: "Phone", amount: Money(2_800), dueDay: 12),
        Bill(name: "Music, family plan", amount: Money(1_099), dueDay: 15),
        Bill(name: "Electricity", amount: Money(7_460), dueDay: 18),
        Bill(name: "Internet", amount: Money(3_999), dueDay: 26),
        Bill(name: "Climbing gym", amount: Money(3_200), dueDay: 31)
    ]

    private static let limits: [UUID: Money] = [
        Category.groceries.id: Money(44_000),
        Category.eatingOut.id: Money(16_000),
        Category.gettingAround.id: Money(9_000),
        Category.home.id: Money(8_000),
        Category.health.id: Money(6_000),
        Category.fun.id: Money(12_000),
        Category.clothes.id: Money(12_000),
        Category.otherID: Money(11_000)
    ]

    /// Fixed, so launch arguments can open them.
    static let firstGoalID = UUID(uuid: (0x9E, 0xA7, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, 0xA1))
    static let reachedGoalID = UUID(uuid: (0x9E, 0xA7, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, 0xA2))

    private static func goals(today: Day) -> [Goal] {
        let month = today.monthKey
        func moves(_ amounts: [Int]) -> [Goal.Movement] {
            amounts.enumerated().map { index, amount in
                let key = month.adding(months: index - amounts.count + 1)
                return Goal.Movement(amount: Money(amount), day: min(key.day(clamping: 2), today))
            }
        }
        return [
            Goal(id: firstGoalID, name: "Two weeks in Lisbon", target: Money(240_000), movements: moves([72_000, 34_000, 30_000, 20_000])),
            Goal(name: "Rainy months", target: Money(500_000), movements: moves([60_000, 15_000, 10_000])),
            Goal(id: reachedGoalID, name: "Secondhand bike", target: Money(38_000), movements: moves([20_000, 18_000, 0]).filter { $0.amount != .zero })
        ]
    }

    // MARK: Transactions

    private struct Line {
        let day: Int
        let amount: Int
        let category: Category
        let note: String
        var kind = Transaction.Kind.expense
    }

    private static let lines: [Line] = [
        Line(day: 1, amount: 6_240, category: .groceries, note: "Greenway Market"),
        Line(day: 1, amount: 2_400, category: .gettingAround, note: "Transit card top-up"),
        Line(day: 2, amount: 480, category: .eatingOut, note: "Coffee, Pilot Lane"),
        Line(day: 3, amount: 1_890, category: .fun, note: "Matinee ticket"),
        Line(day: 3, amount: 1_250, category: .eatingOut, note: "Dumplings after the film"),
        Line(day: 4, amount: 3_415, category: .groceries, note: "Greenway Market"),
        Line(day: 5, amount: 480, category: .eatingOut, note: "Coffee, Pilot Lane"),
        Line(day: 5, amount: 2_199, category: .home, note: "Light bulbs and a very long extension lead for the desk"),
        Line(day: 6, amount: 12_900, category: .clothes, note: "Winter boots"),
        Line(day: 7, amount: 1_460, category: .eatingOut, note: "Lunch with Noor"),
        Line(day: 8, amount: 5_230, category: .groceries, note: "Weekly shop"),
        Line(day: 8, amount: 1_275, category: .health, note: "Pharmacy"),
        Line(day: 9, amount: 480, category: .eatingOut, note: "Coffee, Pilot Lane"),
        Line(day: 10, amount: 1_600, category: .gettingAround, note: "Cab home, missed the last bus"),
        Line(day: 11, amount: 3_850, category: .eatingOut, note: "Dinner, split three ways"),
        Line(day: 12, amount: 2_140, category: .groceries, note: "Corner shop"),
        Line(day: 13, amount: 2_200, category: .other, note: "Birthday card and stamps"),
        Line(day: 14, amount: 4_375, category: .fun, note: "Day at the baths"),
        Line(day: 15, amount: 6_120, category: .groceries, note: "Weekly shop"),
        Line(day: 16, amount: 950, category: .eatingOut, note: "Soup"),
        Line(day: 17, amount: 1_899, category: .home, note: "Shower curtain"),
        Line(day: 17, amount: 2_199, category: .home, note: "Extension lead, returned", kind: .refund),
        Line(day: 18, amount: 480, category: .eatingOut, note: "Coffee, Pilot Lane"),
        Line(day: 18, amount: 2_400, category: .gettingAround, note: "Transit card top-up"),
        Line(day: 19, amount: 2_780, category: .eatingOut, note: "Noodles"),
        Line(day: 20, amount: 3_305, category: .groceries, note: "Greenway Market"),
        Line(day: 20, amount: 3_600, category: .other, note: "Haircut"),
        Line(day: 21, amount: 1_150, category: .fun, note: "Two paperbacks"),
        Line(day: 22, amount: 5_890, category: .groceries, note: "Weekly shop"),
        Line(day: 23, amount: 480, category: .eatingOut, note: "Coffee, Pilot Lane"),
        Line(day: 23, amount: 1_720, category: .health, note: "Contact lens solution"),
        Line(day: 24, amount: 2_650, category: .other, note: "Present for Ines"),
        Line(day: 25, amount: 1_980, category: .eatingOut, note: "Pizza"),
        Line(day: 26, amount: 3_120, category: .groceries, note: "Greenway Market"),
        Line(day: 27, amount: 1_400, category: .gettingAround, note: "Airport train"),
        Line(day: 28, amount: 480, category: .eatingOut, note: "Coffee, Pilot Lane"),
        Line(day: 28, amount: 3_350, category: .home, note: "Paint tester pots"),
        Line(day: 29, amount: 5_475, category: .groceries, note: "Weekly shop"),
        Line(day: 30, amount: 2_890, category: .fun, note: "Quiz night"),
        Line(day: 31, amount: 1_240, category: .eatingOut, note: "Pastries")
    ]

    /// `reversed` runs the same purchases back to front, so past months have their own shape.
    private static func history(for month: MonthKey, percent: Int, reversed: Bool) -> [Transaction] {
        let spending = lines.enumerated().map { index, line in
            let day = month.day(clamping: reversed ? 32 - line.day : line.day)
            return Transaction(
                kind: line.kind,
                amount: Money(line.amount * percent / 100),
                categoryID: line.category.id,
                note: line.note,
                day: day,
                createdAt: moment(on: day, minute: 120 + index)
            )
        }
        let salary = Transaction(
            kind: .income, amount: Money(286_000), categoryID: nil, note: "Salary",
            day: month.first, createdAt: moment(on: month.first, minute: 60)
        )
        let payments = bills.map { bill in
            let due = month.day(clamping: bill.dueDay)
            return Transaction(
                kind: .expense, amount: bill.amount, categoryID: nil, note: bill.name,
                day: due, createdAt: moment(on: due, minute: 0), billID: bill.id
            )
        }
        return [salary] + payments + spending
    }

    private static func entries(for today: Day) -> [Transaction] {
        [
            Transaction(kind: .expense, amount: Money(480), categoryID: Category.eatingOut.id,
                        note: "Coffee, Pilot Lane", day: today, createdAt: moment(on: today, minute: 0)),
            Transaction(kind: .expense, amount: Money(1_135), categoryID: Category.groceries.id,
                        note: "Bread, eggs, the good butter", day: today, createdAt: moment(on: today, minute: 240))
        ]
    }

    /// When a sample entry was made, in order within its day. All of them come before that day has begun
    /// anywhere on earth, so whatever is really added on it is the newest.
    private static func moment(on day: Day, minute: Int) -> Date {
        day.noonUTC.addingTimeInterval(-36 * 3_600 + Double(minute) * 60)
    }

    /// Adds the one purchase that puts the month where the scenario wants it, whatever the date.
    private static func settle(_ ledger: inout Ledger, scenario: Scenario, today: Day) {
        let outlook = MonthOutlook(ledger: ledger, month: today.monthKey, today: today)
        let earlier = max(today.adding(days: -2), today.monthKey.first)
        let evenRemainder = Money(outlook.plannedShare.minor * outlook.daysLeft)
        let purchase: (note: String, amount: Money, day: Day, category: Category)
        switch scenario {
        case .steady:
            return
        case .tight:
            let target = Money(evenRemainder.minor * 55 / 100) - outlook.spentToday
            purchase = ("New washing machine, second payment", outlook.leftThisMonth - target, earlier, .home)
        case .over:
            purchase = ("Dentist, emergency crown", outlook.leftThisMonth + Money(14_210), earlier, .health)
        case .todayOver:
            purchase = ("Last-minute train tickets", outlook.leftToday + Money(1_240), today, .gettingAround)
        }
        guard purchase.amount.minor > 0 else { return }
        ledger.transactions.append(Transaction(
            kind: .expense, amount: purchase.amount, categoryID: purchase.category.id, note: purchase.note,
            day: purchase.day, createdAt: moment(on: purchase.day, minute: 300)
        ))
    }
}
