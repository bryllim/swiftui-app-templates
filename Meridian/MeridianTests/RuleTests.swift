import Foundation
import Testing
@testable import Meridian

struct ConnectionTests {
    private func flight(_ from: Moment, minutes: Int, _ a: String, _ b: String, _ kind: TripItem.Kind = .flight) -> TripItem {
        Stage.item(kind, "\(a) to \(b)", from: from, to: Moment(date: from.date + Double(minutes) * 60, zoneID: Atlas.place(b)!.zoneID), a, b)
    }

    private func problem(_ items: [TripItem]) -> PlanNote.Problem? {
        Connections.check(Stage.trip(items))[items[items.count - 1].id]?.problem
    }

    @Test func aTightChangeIsNotedAndAnEasyOneIsNot() {
        let first = flight(Stage.moment(9), minutes: 120, "LHR", "LIS")
        func next(_ hour: Int, _ minute: Int) -> TripItem { flight(Stage.moment(hour, minute, "LIS"), minutes: 100, "LIS", "LGW") }
        #expect(problem([first, next(12, 29)]) == .shortChange(minutes: 89, needed: 90))
        #expect(problem([first, next(12, 30)]) == nil)
    }

    @Test func howLongToAllowDependsOnWhatFollowsWhat() {
        let flight = flight(Stage.moment(9), minutes: 60, "LHR", "LIS"), train = flight.with(.train), place = flight.with(.place)
        #expect(Connections.needed(from: flight, to: flight) == 90 && Connections.needed(from: train, to: flight) == 75)
        #expect(Connections.needed(from: flight, to: train) == 45 && Connections.needed(from: train, to: train) == 10 && Connections.needed(from: place, to: place) == 10)
    }

    @Test func twoThingsAtOnceAreNotedOnTheLater() {
        let long = Stage.item(.place, "Museum", from: Stage.moment(10), to: Stage.moment(14)), short = Stage.item(.place, "Coffee", from: Stage.moment(11), to: Stage.moment(11, 30))
        let late = Stage.item(.reservation, "Lunch", from: Stage.moment(13), to: Stage.moment(15)), notes = Connections.check(Stage.trip([late, short, long]))
        #expect(notes[long.id] == nil)
        // Lunch clashes with the museum, even though the coffee came between them and is long over.
        #expect(notes[late.id]?.problem == .overlap(with: "Museum", minutes: 60))
    }

    @Test func aStayMayHaveThingsInsideIt() {
        let stay = Stage.item(.stay, "Hotel", from: Stage.moment(15), to: Stage.moment(11, day: 3)), dinner = Stage.item(.reservation, "Dinner", from: Stage.moment(19), to: Stage.moment(21))
        #expect(Connections.check(Stage.trip([stay, dinner])).isEmpty)
    }

    @Test func leavingFromSomewhereElseIsAGap() {
        let there = flight(Stage.moment(9), minutes: 120, "LHR", "LIS"), back = flight(Stage.moment(9, day: 2), minutes: 120, "JFK", "LHR")
        guard case .gap("Lisbon", "New York", let kilometres) = problem([there, back]) else { Issue.record("\(String(describing: problem([there, back])))"); return }
        #expect((5_300...5_500).contains(kilometres))
        // Another airport of the same city is close enough.
        #expect(problem([flight(Stage.moment(9), minutes: 90, "LIS", "LGW"), flight(Stage.moment(18), minutes: 600, "LHR", "HND")]) == nil)
    }

    @Test func endingBeforeItStartsComesFirst() {
        #expect(problem([Stage.item(from: Stage.moment(12), to: Stage.moment(10))]) == .backwards)
    }

    /// The change in Seoul is tight on purpose, so that the note can be seen.
    @Test func theSamplesHaveOneTightChangeAndNothingElse() {
        #expect(Stage.samples.trips.flatMap { Connections.check($0).values.map(\.problem) } == [.shortChange(minutes: 65, needed: 90)])
    }
}

private extension TripItem {
    func with(_ kind: Kind) -> TripItem {
        var copy = self
        copy.kind = kind
        return copy
    }
}

struct ReadinessTests {
    @Test func theSampleTripCountsWhatTheScreenSays() {
        let ready = Readiness(Stage.japan)
        #expect(ready.booked == .init(done: 12, total: 13) && ready.papers == .init(done: 3, total: 4) && ready.packed == .init(done: 8, total: 18), "\(ready)")
        #expect(!ready.isReady && ready.booked.left == 1)
    }

    @Test func nothingToDoIsDoneButAnEmptyTripIsNotReady() {
        let nothing = Readiness.Part(done: 0, total: 0)
        #expect(nothing.share == 1 && nothing.isDone)
        #expect(!Readiness(booked: nothing, papers: nothing, packed: nothing).isReady)
        #expect(Readiness(booked: .init(done: 1, total: 1), papers: nothing, packed: nothing).isReady)
        #expect(!Readiness(booked: .init(done: 1, total: 1), papers: .init(done: 0, total: 1), packed: nothing).isReady)
    }

    @Test func whatNeedsNoBookingIsNotCounted() {
        var free = Stage.item(from: Stage.moment(10), to: Stage.moment(11))
        free.needsBooking = false
        #expect(Readiness(Stage.trip([free])).booked == .init(done: 0, total: 0))
    }

    @Test func aTripPassesThroughItsPhases() throws {
        let trip = Stage.japan, end = try #require(trip.end).date
        func phase(_ now: Date) -> TripPhase { TripPhase(trip, at: now, phone: Stage.london) }
        #expect(phase(Stage.time.now) == .ahead(days: 12))
        #expect(phase(Day(2027, 1, 5).at(23, 59, in: Stage.london)) == .ahead(days: 1))
        #expect(phase(Day(2027, 1, 6).at(0, 1, in: Stage.london)) == .underWay(day: 1, of: 8))
        #expect(phase(Stage.during.now) == .underWay(day: 5, of: 8))
        #expect(phase(end) == .over(daysAgo: 0))
        #expect(phase(end + 3 * 86_400) == .over(daysAgo: 3))
        #expect(TripPhase(Stage.trip([]), at: end, phone: Stage.london) == .unplanned)
    }

    @Test func theRightTripIsOpenedFirst() {
        let book = Stage.samples
        #expect(book.current(at: Stage.time.now)?.id == SampleTrips.japanID)
        #expect(book.current(at: Stage.during.now)?.id == SampleTrips.japanID)
        // It stays up for a while after coming home, then the next one takes over.
        #expect(book.current(at: Day(2027, 1, 15).at(9, in: Stage.london))?.id == SampleTrips.japanID)
        #expect(book.current(at: Day(2027, 1, 20).at(9, in: Stage.london))?.id == SampleTrips.patagoniaID)
        #expect(book.current(at: Day(2029, 1, 1).at(9, in: Stage.london))?.id == SampleTrips.patagoniaID)
        #expect(Logbook().current(at: Stage.time.now) == nil)
    }
}

struct PackingTests {
    @Test func climateFollowsLatitudeAndSeason() {
        #expect(Climate(latitude: 35.7, month: 1) < Climate(latitude: 35.7, month: 7))
        #expect(Climate(latitude: -34, month: 1) > Climate(latitude: -34, month: 7), "the seasons are the other way round in the south")
        #expect(Climate(latitude: 1, month: 1) == .hot && Climate(latitude: 1, month: 7) == .hot)
        #expect(Climate(latitude: 65, month: 1) == .cold)
    }

    @Test func suggestionsLeaveOutWhatIsPacked() {
        let names = Packing.suggestions(for: Stage.japan).map(\.name)
        #expect(!names.isEmpty)
        for packed in ["T-shirts", "Jumpers", "Eye mask", "Toothbrush", "Charger", "Plug adapter"] { #expect(!names.contains(packed), "\(packed) is already in a bag") }
    }

    @Test func countsFollowTheLengthOfTheTrip() {
        func count(_ days: Int) -> Int? {
            Packing.suggestions(for: Stage.trip([], leaves: Day(2027, 1, 6), returns: Day(2027, 1, 5) + days)).first { $0.name == "T-shirts" }?.count
        }
        #expect(count(1) == 1 && count(4) == 4 && count(20) == 7)
        #expect(Packing.suggestions(for: Stage.trip([])).isEmpty, "without dates there is nothing to go on")
    }
}

struct MoneyTests {
    @Test func halvesGoUpAndCoinsAreWhole() {
        #expect(Money(Decimal(string: "1.005")!, currency: "GBP").minorUnits == 101)
        #expect(Money(Decimal(string: "1.004")!, currency: "GBP").minorUnits == 100)
        #expect(Money(Decimal(string: "149.5")!, currency: "JPY").minorUnits == 150)
        #expect(Money(Decimal(string: "1.2345")!, currency: "KWD").minorUnits == 1_235)
    }

    @Test func convertingRoundsOnceToTheOtherCurrencysCoins() {
        #expect(Money(minorUnits: 10_000, currency: "EUR").converted(to: "GBP") == Money(minorUnits: 8_600, currency: "GBP"))
        #expect(Money(minorUnits: 1_000, currency: "EUR").converted(to: "JPY") == Money(minorUnits: 1_630, currency: "JPY"))
        #expect(Money(minorUnits: 1_000, currency: "JPY").converted(to: "EUR") == Money(minorUnits: 613, currency: "EUR"))
        #expect(Money(minorUnits: 5, currency: "EUR").converted(to: "XXX") == nil)
        #expect(Money(minorUnits: 5, currency: "XXX").converted(to: "XXX")?.minorUnits == 5)
    }

    @Test(arguments: [("12", 1_200), ("12.5", 1_250), (".5", 50), ("12.345", 1_235), (" 3 ", 300)])
    func whatIsTypedIsRead(text: String, expected: Int) {
        #expect(Money(typed: text, currency: "EUR", separator: ".")?.minorUnits == expected)
    }

    @Test(arguments: ["", ".", "1.2.3", "-4", "12a", "٣", "1,000", "99999999999999"])
    func whatIsNotAnAmountIsRefused(text: String) { #expect(Money(typed: text, currency: "EUR", separator: ".") == nil) }

    @Test func aCommaWorksWhereItIsTheSeparator() { #expect(Money(typed: "6,84", currency: "EUR", separator: ",")?.minorUnits == 684) }

    @Test func likeIsAddedToLikeBeforeConverting() {
        // Three amounts of one cent are each less than a penny. Together they are three.
        let expenses = (0..<3).map { _ in Expense(id: UUID(), title: "Sweet", amount: Money(minorUnits: 1, currency: "EUR"), day: Stage.today) }
        #expect(Trip.sum(expenses, in: "GBP").minorUnits == 3)
        #expect(Stage.samples.trip(SampleTrips.lisbonID)?.spent(in: "GBP") == Money(minorUnits: 20_305, currency: "GBP"))
    }

    @Test func everyCountryPaysWithSomethingKnown() {
        for country in Set(Atlas.places.map(\.country)) { #expect(Currency.find(Currency.used(in: country)) != nil, "\(country)") }
        #expect(Currency.used(in: "Japan") == "JPY")
    }
}

struct WordingTests {
    private let british = Locale(identifier: "en_GB"), american = Locale(identifier: "en_US")

    @Test func timesFollowTheClockChosen() {
        var settings = Settings()
        func time(_ hour: Int, _ minute: Int, _ clock: Settings.Clock) -> String {
            settings.clock = clock
            return Wording(settings, locale: american).time(Stage.moment(hour, minute)).spoken
        }
        #expect(time(0, 5, .twelve) == "12:05 am" && time(12, 0, .twelve) == "12:00 pm" && time(18, 5, .twelve) == "6:05 pm")
        #expect(time(0, 5, .twentyFour) == "00:05" && time(18, 5, .twentyFour) == "18:05")
        #expect(time(18, 5, .system) == "6:05 pm")
        #expect(Wording(Settings(), locale: british).isTwentyFour)
    }

    @Test func distanceFollowsTheUnits() {
        var miles = Wording()
        miles.units = .miles
        #expect(Wording().distance(100) == "100 km" && miles.distance(100) == "62 mi")
    }

    @Test func datesFollowTheLanguagesOrder() {
        let first = Day(2027, 1, 6), last = Day(2027, 1, 13)
        #expect(Wording.span(first, last, today: Day(2027, 1, 1), locale: british).hasPrefix("6"))
        #expect(Wording.span(first, last, today: Day(2027, 1, 1), locale: american).hasPrefix("January 6"))
        #expect(Wording.span(first, last, today: Stage.today, locale: british).contains("2027"), "the year is said when it is not this one")
        #expect(!Wording.span(first, last, today: Day(2027, 1, 1), locale: british).contains("2027"))
        #expect(!Wording.span(first, first, today: first, locale: british).contains("–"))
    }

    @Test func theClockChangeIsAboutThePersonsClock() throws {
        var wording = Wording()
        let flight = try #require(Stage.japan.item(SampleTrips.flightID))
        #expect(wording.clockChange(flight) == "Your clock goes forward 9 hours. It is 11:20 pm in London.")
        wording.isTwentyFour = true
        #expect(wording.clockChange(flight).hasSuffix("It is 23:20 in London."))
        let home = try #require(Stage.japan.items.last)
        #expect(wording.clockChange(home).hasPrefix("Your clock goes back 9 hours."))
    }

    @Test func durationsAreShort() {
        #expect(Wording.duration(825 * 60) == "13 h 45 min" && Wording.duration(7_200) == "2 h" && Wording.duration(60) == "1 min")
        #expect(Wording.longDuration(minutes: 330) == "5 hours 30 minutes" && Wording.longDuration(minutes: 60) == "1 hour")
    }
}
