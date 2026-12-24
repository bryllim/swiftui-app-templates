import Foundation
import Testing
@testable import Meridian

@MainActor
struct ItemFormTests {
    private func form(_ id: TripItem.ID? = nil, on day: Day? = nil, _ behaviour: MockTripRepository.Behaviour = .normal) async -> ItemFormModel {
        let model = ItemFormModel(desk: Stage.desk(Stage.samples, behaviour), id: id, day: day)
        await model.load()
        return model
    }

    private func saved(_ model: ItemFormModel) async throws -> TripItem? { try await model.desk.repository.logbook().trip(SampleTrips.japanID)?.item(model.draft.id) }

    @Test(arguments: TripItem.Kind.allCases)
    func everyKindCanBeAdded(kind: TripItem.Kind) async throws {
        let model = await form(on: Day(2027, 1, 9))
        model.setKind(kind)
        if kind.isTravel {
            #expect(!model.canSave, "it goes nowhere yet")
            model.choosing = .to
            model.choose(try #require(Atlas.place("ICN")))
        } else if kind != .stay {
            #expect(!model.canSave, "it has no name yet")
            model.title = " Lunch "
        }
        #expect(model.canSave && model.choosing == nil)
        #expect(await model.save())
        let item = try #require(try await saved(model))
        #expect(item.kind == kind && !item.title.isEmpty && item.title == item.title.trimmed && item.duration > 0)
        #expect(kind.isTravel == (item.to != nil))
    }

    @Test(arguments: [SampleTrips.flightID, SampleTrips.trainID, SampleTrips.stayID, SampleTrips.placeID, SampleTrips.unbookedID])
    func openingAndSavingChangesNothing(id: TripItem.ID) async throws {
        let model = await form(id)
        #expect(await model.save())
        #expect(try await model.desk.repository.logbook() == Stage.samples)
    }

    @Test func aFlightIsAsLongAsTheDistanceSays() async throws {
        let model = await form(on: Day(2027, 1, 9))
        model.setKind(.flight)
        for (end, place) in [(ItemFormModel.End.from, "HND"), (.to, "LHR")] {
            model.choosing = end
            model.choose(try #require(Atlas.place(place)))
        }
        #expect((12...13.5).contains(model.draft.duration / 3_600))
        #expect(model.draft.end.zoneID == "Europe/London" && model.draft.start.zoneID == "Asia/Tokyo")
        #expect(model.item.title == "Flight to London")
    }

    @Test func theStartTakesTheEndWithIt() async {
        let model = await form(SampleTrips.placeID), length = model.draft.duration
        model.setStart(model.draft.start.date + 3_600)
        #expect(model.draft.duration == length)
        model.setEnd(model.draft.start.date - 60)
        #expect(!model.canSave && model.warning == "It ends before it starts.")
    }

    @Test func aClashIsSaidBeforeItIsSaved() async throws {
        let model = await form(SampleTrips.placeID)
        #expect(model.warning == nil)
        let soba = try #require(Stage.japan.items.first { $0.title.hasPrefix("Soba") })
        model.setStart(soba.start.date + 1_800)
        #expect(model.warning?.contains("Soba counter") == true)
        #expect(model.canSave, "it is their trip")
    }

    @Test func whatNeedsNoBookingIsNotBooked() async {
        let model = await form(SampleTrips.flightID)
        #expect(model.draft.isBooked)
        model.setNeedsBooking(false)
        #expect(!model.draft.isBooked)
        model.setHeadStart(-5)
        #expect(model.draft.headStart == 0)
    }

    @Test func aFormThatCannotSaveStaysAsItIs() async throws {
        let model = await form(SampleTrips.placeID, .failingWrites)
        model.title = "New name"
        #expect(await model.save() == false)
        #expect(model.title == "New name" && model.desk.board.notice?.kind == .failed)
    }

    @Test func removingTakesItOffTheTrip() async throws {
        let model = await form(SampleTrips.placeID)
        #expect(await model.delete())
        #expect(try await saved(model) == nil)
    }

    @Test func bookingFromTheItemItselfCounts() async throws {
        let desk = Stage.desk(), model = ItemViewModel(desk: desk, id: SampleTrips.unbookedID)
        await model.load()
        await model.setBooked(true)
        #expect(Readiness(try #require(try await desk.repository.logbook().trip(SampleTrips.japanID))).booked == .init(done: 13, total: 13))
    }

    @Test func aFlightsPageHasBothClocksAndItsLight() async throws {
        let model = ItemViewModel(desk: Stage.desk(), id: SampleTrips.flightID)
        await model.load()
        let content = try #require(model.state.value), strip = try #require(content.strip)
        #expect(content.clocks == "Your clock goes forward 9 hours. It is \(content.wording.time(content.item.end.date, in: Stage.london).spoken) in London.")
        #expect(content.light?.hasPrefix("In the dark for") == true && strip.light.count == 121 && !strip.farHours.isEmpty)
        let start = try #require(content.reading(at: 0)), end = try #require(content.reading(at: 1))
        #expect(start.from == content.wording.time(content.item.start) && end.to == content.wording.time(content.item.end))
        #expect(content.gyro(at: 0)?.here != content.gyro(at: 1)?.here)
    }
}

@MainActor
struct TripFormTests {
    @Test func aNewTripIsAddedAndOpened() async throws {
        let desk = Stage.desk(), model = TripFormModel(desk: desk, id: nil)
        await model.load()
        #expect(model.home == "london" && !model.canSave)
        model.choosing = .destination
        model.choose(try #require(Atlas.place("lisbon")))
        #expect(model.canSave && model.choosing == nil)
        #expect(await model.save())
        let trip = try #require(try await desk.repository.logbook().trips.last)
        #expect(trip.name == "Lisbon" && desk.chosen == trip.id && trip.length == 8)
        #expect(trip.papers.map(\.title) == ["Passport", "Travel insurance"])
        let plan = PlanViewModel(desk: desk)
        await plan.load()
        #expect(plan.state.value?.days.count == 8, "an empty trip still shows its days")
    }

    @Test func theLastDayNeverComesFirst() async {
        let model = TripFormModel(desk: Stage.desk(), id: nil)
        await model.load()
        let length = model.returns - model.leaves
        model.setLeaves(model.leaves + 10)
        #expect(model.returns - model.leaves == length)
        model.setReturns(model.leaves - 3)
        #expect(model.returns == model.leaves)
    }

    @Test(arguments: [true, false])
    func movingATripCanTakeItsPlanAlong(movesPlan: Bool) async throws {
        let desk = Stage.desk(), model = TripFormModel(desk: desk, id: SampleTrips.japanID)
        await model.load()
        #expect(!model.canMovePlan)
        model.setLeaves(model.leaves + 7)
        #expect(model.shift == 7 && model.canMovePlan)
        model.movesPlan = movesPlan
        #expect(await model.save())
        let flight = try #require(try await desk.repository.logbook().trip(SampleTrips.japanID)?.item(SampleTrips.flightID))
        #expect(flight.start.day == Day(2027, 1, 6) + (movesPlan ? 7 : 0) && flight.start.minuteOfDay == 9 * 60 + 35)
    }

    @Test func tripsAreOnOneLineWithTodayBetween() async throws {
        let model = TripsViewModel(desk: Stage.desk())
        await model.load()
        let content = try #require(model.state.value)
        #expect(content.past.map(\.name) == ["Lisbon"] && content.ahead.map(\.name) == ["Japan", "Patagonia"])
        #expect(content.ahead[0].gap == 12 && content.ahead[0].isNext && content.ahead[0].isOpen && !content.ahead[1].isNext)
        #expect(content.ahead[0].standing == "In 12 days" && content.past[0].gyro.mood == .home)
    }

    @Test func aDeletedTripCanComeBack() async throws {
        let desk = Stage.desk(), model = TripsViewModel(desk: desk)
        desk.chosen = SampleTrips.lisbonID
        await model.load()
        await model.delete(SampleTrips.lisbonID)
        #expect(try await desk.repository.logbook().trips.count == 2 && desk.chosen == nil)
        await model.desk.board.undo()
        #expect(try await desk.repository.logbook().trip(SampleTrips.lisbonID) == Stage.samples.trip(SampleTrips.lisbonID) && desk.chosen == SampleTrips.lisbonID)
    }
}

/// The date is the phone's before a trip and after it, and that of the place on the way.
@MainActor
struct TodayTests {
    /// Every screen that says what today is, asked at one instant.
    private func today(_ time: FixedTime, trip: Trip.ID? = nil) async throws -> (expense: Day, trips: String, new: Day, rule: Day) {
        let desk = Stage.desk(time: time), expense = ExpenseFormModel(desk: desk, id: nil), trips = TripsViewModel(desk: desk), form = TripFormModel(desk: desk, id: nil)
        desk.chosen = trip
        await expense.load()
        await trips.load()
        await form.load()
        return (expense.day, try #require(trips.state.value).today, form.leaves + -30, desk.today(in: Stage.samples))
    }

    @Test func beforehandItIsThePhonesDate() async throws {
        // Eight in the evening of the 24th in London is already the 25th in Manila.
        let manila = try #require(TimeZone(identifier: "Asia/Manila"))
        let found = try await today(FixedTime(now: Day(2026, 12, 24).at(20, in: Stage.london), zone: manila))
        #expect(found.rule == Day(2026, 12, 25) && found.expense == found.rule && found.new == found.rule)
        #expect(found.trips == Wording.date(found.rule))
    }

    @Test func onTheWayItIsTheDateThere() async throws {
        // Six in the morning of the 10th in Tokyo, on a phone still set to London.
        let found = try await today(FixedTime(now: Day(2027, 1, 10).at(6, in: Stage.tokyo), zone: Stage.london))
        #expect(found.rule == Day(2027, 1, 10) && found.expense == found.rule && found.new == found.rule)
        #expect(found.trips == Wording.date(found.rule))
    }

    @Test func afterwardsItIsThePhonesAgain() throws {
        let end = try #require(Stage.japan.end).date, time = FixedTime(now: end + 3_600, zone: Stage.tokyo)
        #expect(Stage.japan.today(at: time.now, phone: time.zone) == time.today)
        #expect(TripPhase(Stage.japan, at: time.now, phone: time.zone) == .over(daysAgo: max(time.today - Stage.japan.end!.day, 0)))
    }
}

@MainActor
struct MoneyViewModelTests {
    @Test func spendingIsAddedUpByDay() async throws {
        let desk = Stage.desk(), model = MoneyViewModel(desk: desk)
        await model.load()
        #expect(model.state.isEmpty, "nothing is spent in Japan yet")
        desk.chosen = SampleTrips.lisbonID
        await model.load()
        let content = try #require(model.state.value)
        #expect(content.sections.count == 4 && content.sections[0].day > content.sections[1].day)
        #expect(content.days.count == 5 && content.days.map(\.share).max() == 1)
        #expect(content.detail.hasSuffix("Converted at sample rates."))
        let day = content.sections[1].day
        model.choose(day)
        #expect(model.sections.map(\.day) == [day])
        model.choose(day)
        #expect(model.sections.count == 4)
    }

    @Test func anExpenseIsAddedChangedAndRemoved() async throws {
        let desk = Stage.desk(time: Stage.during), model = ExpenseFormModel(desk: desk, id: nil)
        await model.load()
        #expect(model.currency == "JPY" && model.day == Stage.during.today && !model.canSave)
        (model.title, model.amount) = ("Ramen", "1200")
        #expect(await model.save())
        let made = try #require(try await desk.repository.logbook().trip(SampleTrips.japanID)?.expenses.first)
        #expect(made.amount == Money(minorUnits: 1_200, currency: "JPY"))
        let edit = ExpenseFormModel(desk: desk, id: made.id)
        await edit.load()
        #expect(edit.title == "Ramen" && edit.amount == "1200")
        edit.amount = "0"
        #expect(!edit.canSave)
        #expect(await edit.delete())
        #expect(try await desk.repository.logbook().trip(SampleTrips.japanID)?.expenses.isEmpty == true)
    }

    @Test func theConverterNeverHasTheSameMoneyTwice() async {
        let model = ConverterModel(desk: Stage.desk())
        await model.load()
        #expect(model.from == "JPY" && model.to == "GBP" && model.table.count == 5)
        model.choosing = .from
        model.choose("GBP")
        #expect(model.from == "GBP" && model.to == "JPY")
        model.swap()
        #expect(model.from == "JPY")
        model.amount = "x"
        #expect(model.result == "–")
    }

    @Test func settingsAreKeptAndUsed() async throws {
        let desk = Stage.desk(), model = SettingsViewModel(desk: desk), item = ItemViewModel(desk: desk, id: SampleTrips.flightID)
        await model.load()
        await model.set(\.units, .miles)
        await model.set(\.clock, .twentyFour)
        await item.load()
        #expect(item.state.value?.facts.first?.value.hasSuffix("mi") == true)
        #expect(item.state.value?.clocks?.contains("23:20") == true)
    }

    @Test func papersAreAddedTickedAndRemoved() async throws {
        let desk = Stage.desk(), model = PapersViewModel(desk: desk)
        await model.load()
        model.newTitle = "  "
        await model.add()
        model.newTitle = " Visa "
        await model.add()
        #expect(model.newTitle.isEmpty)
        await model.load()
        let visa = try #require(model.state.value?.papers.last)
        #expect(visa.title == "Visa" && model.state.value?.ready == .init(done: 3, total: 5))
        await model.toggle(visa.id)
        await model.load()
        await model.remove(try #require(model.state.value?.papers.first))
        await model.desk.board.undo()
        await model.load()
        #expect(model.state.value?.papers.map(\.title) == ["Passport", "Entry form", "Travel insurance", "Rail pass voucher", "Visa"])
        #expect(model.state.value?.ready.done == 4)
    }
}

@MainActor
struct LaunchTests {
    @Test(arguments: ["trips", "trip-new", "trip-edit", "item", "item-new", "item-edit", "papers", "thing", "thing-new", "bag", "money", "expense", "expense-new", "convert", "settings"])
    func everySheetHasAName(name: String) {
        let app = LaunchOptions(arguments: ["Meridian", "-screen", name, "-state", "loaded"]).makeEnvironment()
        #expect(!app.root.sheets.isEmpty)
    }

    @Test func argumentsChooseTheMomentAndTheState() async {
        let app = LaunchOptions(arguments: ["Meridian", "-screen", "plan", "-when", "during", "-appearance", "light", "-trip", "japan"]).makeEnvironment()
        #expect(app.root.tab == .plan && app.root.settings.appearance == .light)
        await app.now.load()
        #expect(app.now.state.value?.gyro.mood == .travelling)
        let empty = LaunchOptions(arguments: ["Meridian", "-state", "empty"]).makeEnvironment()
        await empty.now.load()
        #expect(empty.now.state.isEmpty)
        let refusing = LaunchOptions(arguments: ["Meridian", "-writes", "fail"]).makeEnvironment()
        await #expect(throws: RepositoryError.unwritable) { try await refusing.desk.repository.delete(SampleTrips.japanID) }
    }
}
