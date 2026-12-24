import Foundation
import Observation

/// One day on the spending ruler.
struct SpendDay: Hashable, Sendable, Identifiable {
    var day: Day
    var weekday: String
    var number: String
    var amount: Money
    /// Of the most spent in one day.
    var share: Double
    var spoken: String
    var id: Day { day }
}

struct ExpenseRow: Hashable, Sendable, Identifiable {
    var id: Expense.ID
    var title: String
    /// In the money it was paid with.
    var amount: String
    /// In the money everything is added up in, if that is another.
    var converted: String?
}

struct MoneyContent: Hashable, Sendable {
    struct Section: Hashable, Sendable, Identifiable {
        var day: Day
        var title: String
        var total: String
        var rows: [ExpenseRow]
        var id: Day { day }
    }

    var trip: String
    var total: String
    /// Said under the total: how much a day, and where the rates come from if any were used.
    var detail: String
    var days: [SpendDay]
    /// Newest first.
    var sections: [Section]

    init(trip: Trip, currency: String) {
        self.trip = trip.name
        let spent = trip.spent(in: currency), byDay = Dictionary(grouping: trip.expenses, by: \.day)
        total = Wording.money(spent)
        let first = [trip.start?.day, byDay.keys.min()].compactMap { $0 }.min(), last = [trip.end?.day, byDay.keys.max()].compactMap { $0 }.max()
        let sums = byDay.mapValues { Trip.sum($0, in: currency) }, most = max(sums.values.map(\.minorUnits).max() ?? 0, 1)
        days = first.flatMap { first in last.map { last in
            (first.number...max(first.number, last.number)).map { number in
                let day = Day(number: number), amount = sums[day] ?? Money(minorUnits: 0, currency: currency)
                return SpendDay(day: day, weekday: Wording.shortWeekday(day), number: "\(day.civil.day)", amount: amount, share: Double(amount.minorUnits) / Double(most),
                                spoken: "\(Wording.longDate(day)), \(Wording.money(amount))")
            }
        } } ?? []
        sections = byDay.keys.sorted(by: >).map { day in
            Section(day: day, title: Wording.longDate(day), total: Wording.money(sums[day] ?? spent), rows: (byDay[day] ?? []).map { expense in
                ExpenseRow(id: expense.id, title: expense.title, amount: Wording.money(expense.amount),
                           converted: expense.amount.currency == currency ? nil : expense.amount.converted(to: currency).map { Wording.money($0) })
            })
        }
        let isMixed = trip.expenses.contains { $0.amount.currency != currency }
        let average = Wording.money(Money(spent.decimal / Decimal(max(byDay.count, 1)), currency: currency))
        detail = "\(average) a day on \(Wording.plural(byDay.count, "day"))." + (isMixed ? " Converted at sample rates." : "")
    }
}

/// What the trip has cost so far.
@MainActor
@Observable
final class MoneyViewModel: ScreenModel {
    var state = LoadState<MoneyContent>.loading
    let desk: Desk
    /// One day to look at on its own.
    private(set) var chosen: Day?

    init(desk: Desk) { self.desk = desk }

    func content(from logbook: Logbook) throws -> MoneyContent? {
        let trip = try logbook.open(desk)
        if let chosen, !trip.expenses.contains(where: { $0.day == chosen }) { self.chosen = nil }
        return trip.expenses.isEmpty ? nil : MoneyContent(trip: trip, currency: logbook.settings.currency)
    }

    /// Shows one day. Choosing it again shows them all.
    func choose(_ day: Day) { chosen = chosen == day ? nil : day }

    var sections: [MoneyContent.Section] {
        guard let content = state.value else { return [] }
        return chosen.map { day in content.sections.filter { $0.day == day } } ?? content.sections
    }
}

/// Something paid for.
@MainActor
@Observable
final class ExpenseFormModel: FormModel {
    var state = LoadState<Trip>.loading
    let desk: Desk
    let id: Expense.ID?

    var title = ""
    var amount = ""
    var currency = "EUR"
    var day: Day
    var isChoosingCurrency = false

    init(desk: Desk, id: Expense.ID?) {
        (self.desk, self.id) = (desk, id)
        day = desk.time.today
    }

    var isNew: Bool { id == nil }
    private var money: Money? { Money(typed: amount, currency: currency) }
    var canSave: Bool { !title.trimmed.isEmpty && (money?.minorUnits ?? 0) > 0 }

    func content(from logbook: Logbook) throws -> Trip? {
        let trip = try logbook.open(desk)
        if let id {
            guard let expense = trip.expenses.first(where: { $0.id == id }) else { throw RepositoryError.tripMissing }
            (title, currency, day) = (expense.title, expense.amount.currency, expense.day)
            amount = expense.amount.decimal.formatted(.number.grouping(.never).precision(.fractionLength(Currency.digits(currency))))
        } else {
            let now = desk.time.now
            currency = Currency.used(in: Atlas.place(trip.place(at: now))?.country ?? "")
            day = desk.today(in: logbook)
            // Remembered at home afterwards, it belongs to the last day of the trip.
            if let first = trip.start?.day, let last = trip.end?.day, day > last { day = max(first, last) }
        }
        return trip
    }

    func save() async -> Bool {
        guard canSave, let money, let trip = state.value else { return false }
        let expense = Expense(id: id ?? UUID(), title: title.trimmed, amount: money, day: day)
        return await perform {
            try await desk.repository.update(trip.id) { trip in
                if let index = trip.expenses.firstIndex(where: { $0.id == expense.id }) { trip.expenses[index] = expense } else { trip.expenses.append(expense) }
            }
        }
    }

    func delete() async -> Bool {
        guard let trip = state.value, let index = trip.expenses.firstIndex(where: { $0.id == id }) else { return false }
        let expense = trip.expenses[index], repository = desk.repository
        return await perform(saying: "\(expense.title) deleted", undo: {
            try await repository.update(trip.id) { $0.expenses.insert(expense, at: min(index, $0.expenses.count)) }
        }, {
            try await repository.update(trip.id) { $0.expenses.removeAll { $0.id == expense.id } }
        })
    }
}
