import Foundation

/// Everything the app knows, in one value. Screens read it; `LedgerChange` is the only way to edit it.
struct Ledger: Hashable, Codable, Sendable {
    /// Bump when the stored shape changes, and migrate in the repository.
    static let currentVersion = 1

    var version = Ledger.currentVersion
    var currency: Currency
    var categories: [Category]
    var transactions: [Transaction]
    var bills: [Bill]
    var goals: [Goal]
    /// Sorted by month. A month without its own plan inherits the latest earlier one.
    var plans: [MonthPlan]

    static func blank(currency: Currency = .usd) -> Ledger {
        Ledger(currency: currency, categories: Category.starters, transactions: [], bills: [], goals: [], plans: [])
    }

    func plan(for month: MonthKey) -> MonthPlan {
        var plan = plans.last { $0.month <= month } ?? plans.first ?? MonthPlan(month: month)
        plan.month = month
        return plan
    }

    func category(_ id: UUID?) -> Category? { categories.first { $0.id == id } }
    func transaction(_ id: UUID) -> Transaction? { transactions.first { $0.id == id } }
    func bill(_ id: UUID?) -> Bill? { bills.first { $0.id == id } }
    func goal(_ id: UUID) -> Goal? { goals.first { $0.id == id } }

    func transactions(in month: MonthKey) -> [Transaction] {
        transactions.filter { $0.day.monthKey == month }
    }

    func payment(of bill: Bill, in month: MonthKey) -> Transaction? {
        transactions.first { $0.billID == bill.id && $0.day.monthKey == month }
    }
}

/// Every edit the app can make.
enum LedgerChange: Sendable {
    case saveTransaction(Transaction)
    case removeTransaction(UUID)
    case saveCategory(Category, limit: Money, month: MonthKey)
    case removeCategory(UUID)
    case saveBill(Bill)
    case removeBill(UUID)
    case saveGoal(Goal)
    case removeGoal(UUID)
    case moveSavings(goal: UUID, Goal.Movement)
    case setMonth(MonthKey, income: Money, setAside: Money)
    case setCurrency(Currency)
}

extension Ledger {
    func applying(_ change: LedgerChange) -> Ledger {
        var ledger = self
        ledger.apply(change)
        return ledger
    }

    mutating func apply(_ change: LedgerChange) {
        switch change {
        case .saveTransaction(let transaction): transactions.upsert(transaction)
        case .removeTransaction(let id): transactions.removeAll { $0.id == id }
        case .saveCategory(let category, let limit, let month):
            if categories.contains(where: { $0.id == category.id }) {
                categories.upsert(category)
            } else {
                // "Everything else" stays last, where people expect to find it.
                let end = categories.firstIndex(where: \.isOther) ?? categories.endIndex
                categories.insert(category, at: end)
            }
            updatePlan(for: month) { $0.limits[category.id] = limit }
        case .removeCategory(let id): removeCategory(id)
        case .saveBill(let bill): bills.upsert(bill)
        case .removeBill(let id): bills.removeAll { $0.id == id }
        case .saveGoal(let goal): goals.upsert(goal)
        case .removeGoal(let id): goals.removeAll { $0.id == id }
        case .moveSavings(let id, let movement):
            guard let index = goals.firstIndex(where: { $0.id == id }) else { return }
            goals[index].movements.append(movement)
        case .setMonth(let month, let income, let setAside):
            updatePlan(for: month) {
                $0.income = income
                $0.setAside = setAside
            }
        case .setCurrency(let currency): relabel(to: currency)
        }
    }

    private mutating func updatePlan(for month: MonthKey, _ edit: (inout MonthPlan) -> Void) {
        var plan = plan(for: month)
        edit(&plan)
        if let index = plans.firstIndex(where: { $0.month == month }) {
            plans[index] = plan
        } else {
            plans.append(plan)
            plans.sort { $0.month < $1.month }
        }
    }

    private mutating func removeCategory(_ id: UUID) {
        guard id != Category.otherID else { return }
        categories.removeAll { $0.id == id }
        for index in transactions.indices where transactions[index].categoryID == id {
            transactions[index].categoryID = Category.otherID
        }
        for index in plans.indices { plans[index].limits[id] = nil }
    }

    /// Changes the label, not the value: 12.50 dollars becomes 12.50 euros. When the new currency
    /// has fewer decimals each amount is rounded to the nearest unit it can hold.
    private mutating func relabel(to newCurrency: Currency) {
        let old = currency.minorPerMajor
        let new = newCurrency.minorPerMajor
        currency = newCurrency
        guard old != new else { return }
        let convert = { (money: Money) -> Money in
            if new > old { return Money(money.minor * (new / old)) }
            let step = old / new
            let rounded = (abs(money.minor) + step / 2) / step
            return Money(money.isNegative ? -rounded : rounded)
        }
        for index in transactions.indices { transactions[index].amount = convert(transactions[index].amount) }
        for index in bills.indices { bills[index].amount = convert(bills[index].amount) }
        for index in goals.indices {
            goals[index].target = convert(goals[index].target)
            for move in goals[index].movements.indices {
                goals[index].movements[move].amount = convert(goals[index].movements[move].amount)
            }
        }
        for index in plans.indices {
            plans[index].income = convert(plans[index].income)
            plans[index].setAside = convert(plans[index].setAside)
            plans[index].limits = plans[index].limits.mapValues(convert)
        }
    }
}

private extension Array where Element: Identifiable {
    mutating func upsert(_ element: Element) {
        if let index = firstIndex(where: { $0.id == element.id }) {
            self[index] = element
        } else {
            append(element)
        }
    }
}

extension Category {
    /// Fixed identifiers, so seeded data and tests can refer to them.
    static func starter(_ index: UInt8, _ name: String, _ symbol: String) -> Category {
        Category(id: UUID(uuid: (0x9E, 0xA7, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, index)), name: name, symbol: symbol)
    }

    static let groceries = starter(1, "Groceries", "basket")
    static let eatingOut = starter(2, "Eating out", "cutlery")
    static let gettingAround = starter(3, "Getting around", "bus")
    static let home = starter(4, "Home", "house")
    static let health = starter(5, "Health", "cross")
    static let fun = starter(6, "Going out", "ticket")
    static let clothes = starter(7, "Clothes", "shirt")

    static let starters: [Category] = [groceries, eatingOut, gettingAround, home, health, fun, clothes, other]
}
