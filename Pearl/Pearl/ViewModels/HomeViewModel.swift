import Foundation
import Observation

struct HomeSnapshot: Hashable, Sendable {
    let outlook: MonthOutlook
    let series: MonthSeries
    let money: MoneyFormat
    let categories: [CategoryStatus]
    /// This month's unpaid bills, soonest first. One past its date stays until it is paid.
    let upcoming: [BillStatus]
    let story: HomeStory
}

@MainActor
@Observable
final class HomeViewModel: LedgerScreenModel {
    let repository: any LedgerRepository
    var state: LoadState<HomeSnapshot> = .loading
    /// The day under the finger while the line is being read. Nil the rest of the time.
    private(set) var readingDay: Day?
    private let clock: AppClock

    init(repository: any LedgerRepository, clock: AppClock) {
        self.repository = repository
        self.clock = clock
    }

    func state(for ledger: Ledger) -> LoadState<HomeSnapshot> {
        let today = clock.today
        let month = today.monthKey
        guard ledger.plan(for: month).income > .zero || !ledger.transactions.isEmpty else { return .empty }

        let money = MoneyFormat(currency: ledger.currency)
        let outlook = MonthOutlook(ledger: ledger, month: month, today: today)
        let series = MonthSeries(ledger: ledger, month: month, today: today)
        return .loaded(HomeSnapshot(
            outlook: outlook,
            series: series,
            money: money,
            categories: CategoryStatus.all(in: ledger, month: month).filter { $0.limit > .zero || $0.spent > .zero },
            upcoming: BillStatus.all(in: ledger, month: month, today: today).filter { !$0.isPaid },
            story: HomeStory(outlook: outlook, ahead: series.points.last?.ahead ?? .zero, money: money)
        ))
    }

    /// The words and figure to show: the day being read, or where things stand now.
    func story(in snapshot: HomeSnapshot) -> HomeStory {
        guard let readingDay, let point = snapshot.series.point(on: readingDay) else { return snapshot.story }
        return HomeStory(day: point, money: snapshot.money)
    }

    /// Reads one day of the line. Days that have not happened have nothing to say, so it stops at today.
    func read(_ day: Day) {
        let today = clock.today
        readingDay = min(max(day, today.monthKey.first), today)
    }

    func stopReading() { readingDay = nil }

    func step(_ days: Int) { read((readingDay ?? clock.today).adding(days: days)) }
}
