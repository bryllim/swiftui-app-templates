import Foundation
import Testing
@testable import Pearl

@Suite("Today's number")
struct OutlookTests {
    private let today = Fixture.today

    @Test("An untouched month is shared evenly over the days left")
    func evenShare() {
        // 21 days left on the 11th of a 31-day month.
        let outlook = Fixture.ledger().outlook()
        #expect(outlook.daysLeft == 21)
        #expect(outlook.todayShare == Money(310_000 / 21))
        #expect(outlook.leftToday == outlook.todayShare)
    }

    @Test("Spending today comes straight off today, not off the share")
    func spendingToday() {
        var ledger = Fixture.ledger()
        let before = ledger.outlook()
        ledger.apply(.saveTransaction(Fixture.entry(.expense, 1_000)))
        let after = ledger.outlook()
        #expect(after.todayShare == before.todayShare)
        #expect(after.leftToday == before.leftToday - Money(1_000))
    }

    @Test("Savings and unpaid bills are kept back")
    func keptBack() {
        var ledger = Fixture.ledger(setAside: 10_000)
        ledger.bills = [Bill(name: "Rent", amount: Money(90_000), dueDay: 28)]
        #expect(ledger.outlook().everydayPool == Money(210_000))
    }

    @Test("Paying a bill does not move the number")
    func payingABill() {
        var ledger = Fixture.ledger()
        let bill = Bill(name: "Phone", amount: Money(2_800), dueDay: 12)
        ledger.bills = [bill]
        let before = ledger.outlook().leftToday
        ledger.apply(.saveTransaction(Fixture.entry(.expense, 2_800, bill: bill.id)))
        #expect(ledger.outlook().leftToday == before)
        #expect(ledger.outlook().billsToCome == .zero)
        #expect(ledger.outlook().spentToday == .zero)
    }

    @Test("A bill that comes in higher only costs the difference")
    func higherBill() {
        var ledger = Fixture.ledger()
        let bill = Bill(name: "Electricity", amount: Money(7_000), dueDay: 5)
        ledger.bills = [bill]
        let before = ledger.outlook().leftThisMonth
        ledger.apply(.saveTransaction(Fixture.entry(.expense, 7_500, bill: bill.id)))
        #expect(ledger.outlook().leftThisMonth == before - Money(500))
    }

    @Test("Logging the expected payday changes nothing, and extra income counts")
    func income() {
        var ledger = Fixture.ledger()
        let before = ledger.outlook().leftToday
        ledger.apply(.saveTransaction(Fixture.entry(.income, 310_000)))
        #expect(ledger.outlook().leftToday == before)
        ledger.apply(.saveTransaction(Fixture.entry(.income, 21_000)))
        #expect(ledger.outlook().income == Money(331_000))
        #expect(ledger.outlook().leftToday > before)
    }

    @Test("A refund today is spread over the days left")
    func refund() {
        var ledger = Fixture.ledger()
        let before = ledger.outlook()
        ledger.apply(.saveTransaction(Fixture.entry(.refund, 21_000)))
        let after = ledger.outlook()
        #expect(after.leftToday == before.leftToday + Money(1_000))
        #expect(after.leftThisMonth == before.leftThisMonth + Money(21_000))
        #expect(after.spentToday == .zero)
    }

    @Test("Last month's spending stays in last month")
    func monthBoundary() {
        var ledger = Fixture.ledger()
        let before = ledger.outlook()
        ledger.apply(.saveTransaction(Fixture.entry(.expense, 50_000, on: Day(2026, 4, 30))))
        #expect(ledger.outlook() == before)
        #expect(ledger.outlook(Day(2026, 5, 1)).spentBefore == .zero)
    }

    @Test("On the last day everything left is today's")
    func lastDay() {
        var ledger = Fixture.ledger()
        ledger.apply(.saveTransaction(Fixture.entry(.expense, 300_001, on: Day(2026, 5, 2))))
        let outlook = ledger.outlook(Day(2026, 5, 31))
        #expect(outlook.daysLeft == 1)
        #expect(outlook.leftToday == Money(9_999))
        #expect(outlook.tomorrowShare == nil)
    }

    @Test("Past today's share is not the same as past the month")
    func overToday() {
        var ledger = Fixture.ledger()
        ledger.apply(.saveTransaction(Fixture.entry(.expense, 20_000)))
        let outlook = ledger.outlook()
        #expect(outlook.leftToday.isNegative)
        #expect(outlook.pace == .low)
        #expect(outlook.tomorrowShare == Money(290_000 / 20))
    }

    @Test("Once the month is spent, it is over")
    func overMonth() {
        var ledger = Fixture.ledger()
        ledger.apply(.saveTransaction(Fixture.entry(.expense, 324_210, on: Day(2026, 5, 9))))
        #expect(ledger.outlook().pace == .over)
        #expect(ledger.outlook().leftThisMonth == Money(-14_210))
    }

    @Test("Pace falls through each state as money goes")
    func paces() {
        func pace(spentEarlier: Int) -> MonthPace {
            var ledger = Fixture.ledger()
            ledger.apply(.saveTransaction(Fixture.entry(.expense, spentEarlier, on: Day(2026, 5, 3))))
            return ledger.outlook().pace
        }
        // An even month would have spent 100,000 before the 11th.
        #expect(pace(spentEarlier: 90_000) == .ahead)
        #expect(pace(spentEarlier: 130_000) == .behind)
        #expect(pace(spentEarlier: 200_000) == .low)
        #expect(pace(spentEarlier: 310_001) == .over)
    }

    @Test("Savings past the set-aside come out of everyday money, and withdrawals go back in")
    func savings() {
        var ledger = Fixture.ledger(setAside: 10_000)
        let goal = Goal(name: "Lisbon", target: Money(100_000))
        ledger.goals = [goal]
        let before = ledger.outlook().everydayPool
        ledger.apply(.moveSavings(goal: goal.id, Goal.Movement(amount: Money(10_000), day: today)))
        #expect(ledger.outlook().everydayPool == before)
        ledger.apply(.moveSavings(goal: goal.id, Goal.Movement(amount: Money(5_000), day: today)))
        #expect(ledger.outlook().everydayPool == before - Money(5_000))
        ledger.apply(.moveSavings(goal: goal.id, Goal.Movement(amount: Money(-3_000), day: today)))
        #expect(ledger.outlook().everydayPool == before - Money(2_000))
        #expect(ledger.goals[0].saved == Money(12_000))
    }
}

@Suite("Month series")
struct MonthSeriesTests {
    @Test("Levels run down from the pool, day by day, to match today's outlook")
    func levels() throws {
        var ledger = Fixture.ledger()
        ledger.apply(.saveTransaction(Fixture.entry(.expense, 5_000, on: Day(2026, 5, 1))))
        ledger.apply(.saveTransaction(Fixture.entry(.refund, 2_000, on: Day(2026, 5, 4))))
        let series = MonthSeries(ledger: ledger, month: Fixture.month, today: Fixture.today)
        #expect(series.points.count == 11)
        #expect(series.points[0].level == Money(305_000))
        #expect(series.points[3].spent == Money(-2_000))
        #expect(series.points[3].level == Money(307_000))
        #expect(try #require(series.points.last).level == ledger.outlook().leftThisMonth)
    }

    @Test("The plan reaches zero exactly at the end of the month")
    func plan() throws {
        let series = MonthSeries(ledger: Fixture.ledger(), month: Fixture.month, today: Day(2026, 5, 31))
        #expect(series.points.count == 31)
        #expect(series.points[0].planned == Money(300_000))
        #expect(try #require(series.points.last).planned == .zero)
    }

    @Test("A past month is whole, a coming one is empty")
    func otherMonths() {
        let ledger = Fixture.ledger()
        #expect(MonthSeries(ledger: ledger, month: MonthKey(year: 2026, month: 4), today: Fixture.today).points.count == 30)
        #expect(MonthSeries(ledger: ledger, month: MonthKey(year: 2026, month: 6), today: Fixture.today).points.isEmpty)
    }

    @Test("The curve passes through its points and never overshoots a drop")
    func curve() {
        let points = [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 90), CGPoint(x: 30, y: 90)]
        let curve = SmoothCurve(points)
        for point in points { #expect(abs(curve.y(at: point.x) - point.y) < 0.001) }
        for x in stride(from: 0.0, through: 30, by: 0.5) {
            #expect((-0.001...90.001).contains(curve.y(at: x)))
        }
    }
}
