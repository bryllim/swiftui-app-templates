import Foundation
import Testing
@testable import Slowgoods

struct WorkingDaysTests {
    private let calendar = TestCalendar.gregorian()

    @Test func weekendsDoNotCount() {
        // Friday 4 December 2026.
        let friday = TestCalendar.date(2026, 12, 4, 10)
        #expect(WorkingDays.adding(1, to: friday, calendar: calendar) == TestCalendar.date(2026, 12, 7, 10))
        #expect(WorkingDays.adding(6, to: friday, calendar: calendar) == TestCalendar.date(2026, 12, 14, 10))
    }

    @Test func orderingAtTheWeekendStartsOnMonday() {
        let saturday = TestCalendar.date(2026, 12, 5)
        #expect(WorkingDays.adding(1, to: saturday, calendar: calendar) == TestCalendar.date(2026, 12, 7))
    }

    @Test func countsAcrossMonthsAndYears() {
        #expect(WorkingDays.adding(3, to: TestCalendar.date(2026, 12, 30), calendar: calendar) == TestCalendar.date(2027, 1, 4))
        #expect(WorkingDays.adding(1, to: TestCalendar.date(2028, 2, 28), calendar: calendar) == TestCalendar.date(2028, 2, 29))
    }

    /// Clocks go forward on 28 March 2027 and back on 25 October 2026. The hour on the clock must not move.
    @Test(arguments: [(2027, 3, 26), (2026, 10, 23)])
    func clockChangesDoNotShiftTheHour(year: Int, month: Int, day: Int) {
        let friday = TestCalendar.date(year, month, day, 9, 30)
        let monday = WorkingDays.adding(1, to: friday, calendar: calendar)
        #expect(calendar.dateComponents([.weekday, .hour, .minute], from: monday) == DateComponents(hour: 9, minute: 30, weekday: 2))
    }

    @Test func deliveryPromisesARange() {
        let monday = TestCalendar.date(2026, 11, 30)
        let standard = DeliveryMethod.standard.arrival(from: monday, calendar: calendar)
        #expect(standard == TestCalendar.date(2026, 12, 4)...TestCalendar.date(2026, 12, 8))
        #expect(DeliveryMethod.express.arrival(from: monday, calendar: calendar).lowerBound == TestCalendar.date(2026, 12, 2))
    }
}

struct OrderJourneyTests {
    private let calendar = TestCalendar.gregorian()

    @Test(arguments: DeliveryMethod.allCases) func stopsAreInOrderWheneverItIsPlaced(method: DeliveryMethod) {
        for hour in 0..<24 * 8 {
            let placed = TestCalendar.date(2026, 10, 20, 0, 15).addingTimeInterval(Double(hour) * 3600)
            let dates = OrderJourney(placedAt: placed, method: method, calendar: calendar).stops.map(\.date)
            #expect(dates == dates.sorted(), "placed \(placed)")
            #expect(dates.count == OrderJourney.Stage.allCases.count)
        }
    }

    @Test func stagesFollowTheClock() {
        let journey = OrderJourney(placedAt: TestCalendar.date(2026, 11, 30, 9), method: .standard, calendar: calendar)
        #expect(journey.stage(at: TestCalendar.date(2026, 11, 29)) == .placed)
        #expect(journey.stage(at: TestCalendar.date(2026, 12, 1, 11)) == .packed)
        #expect(journey.stage(at: TestCalendar.date(2026, 12, 3)) == .onTheWay)
        #expect(journey.stage(at: TestCalendar.date(2026, 12, 8, 14, 59)) == .nearby)
        #expect(journey.stage(at: TestCalendar.date(2026, 12, 8, 15)) == .arrived)
    }

    @Test func progressOnlyEverGoesForward() {
        let placed = TestCalendar.date(2026, 11, 30, 9)
        let journey = OrderJourney(placedAt: placed, method: .standard, calendar: calendar)
        let steps = (0...300).map { journey.progress(at: placed.addingTimeInterval(Double($0) * 3600)) }
        #expect(steps.first == 0)
        #expect(steps.last == 1)
        #expect(zip(steps, steps.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(journey.progress(at: placed.addingTimeInterval(-100)) == 0)
    }

    @Test(arguments: [0.05, 0.22, 0.3, 0.6, 0.78, 0.95]) func dateAndProgressAreInverses(progress: Double) {
        let journey = OrderJourney(placedAt: TestCalendar.date(2026, 11, 30, 9), method: .standard, calendar: calendar)
        #expect(abs(journey.progress(at: journey.date(at: progress)) - progress) < 0.0001)
    }
}

struct AddressTests {
    @Test func aGoodAddressHasNoProblems() {
        #expect(TestShop.address.problems.isEmpty)
        #expect(Address().problems.count == Address.Field.allCases.count)
    }

    @Test(arguments: [("ada@example.com", true), (" ada@example.com ", true), ("a.b+c@mail.example.co.uk", true), ("ada", false), ("ada@", false),
                      ("@example.com", false), ("ada@example", false), ("ada@example..com", false), ("a da@example.com", false), ("a@b@c.com", false)])
    func emailCatchesSlips(email: String, isFine: Bool) {
        var address = TestShop.address
        address.email = email
        #expect((address.problem(with: .email) == nil) == isFine)
    }

    @Test func aStreetNeedsANumber() {
        var address = TestShop.address
        address.street = "Hoogstraat"
        #expect(address.problem(with: .street)?.contains("house number") == true)
    }

    @Test func tidyingTrimsEveryField() {
        var address = TestShop.address
        address.town = "  Delft \n"
        #expect(address.tidied == TestShop.address)
    }
}
