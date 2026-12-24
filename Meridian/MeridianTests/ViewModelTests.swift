import Foundation
import Testing
@testable import Meridian

@MainActor
struct ScreenStateTests {
    @Test func everyScreenIsEmptyWithoutTrips() async {
        let desk = Stage.desk(Logbook()), now = NowViewModel(desk: desk), plan = PlanViewModel(desk: desk), pack = PackViewModel(desk: desk), trips = TripsViewModel(desk: desk)
        #expect(now.state.isLoading)
        for model in [now, plan, pack, trips] as [any ScreenModel] { await model.load() }
        #expect(now.state.isEmpty && plan.state.isEmpty && pack.state.isEmpty && trips.state.isEmpty)
    }

    @Test func aFailedReadCanBeTriedAgain() async {
        let desk = Stage.desk(Stage.samples, .failingReads(1)), model = NowViewModel(desk: desk)
        await model.load()
        #expect(model.state.failure?.title == "Your trips would not open")
        await model.retry()
        #expect(model.state.value?.title == "Japan")
    }

    @Test func aFormOpenedAfterItsSubjectWentSaysSo() async {
        let desk = Stage.desk()
        for model in [ItemFormModel(desk: desk, id: UUID()), ExpenseFormModel(desk: desk, id: UUID()), BagFormModel(desk: desk, id: UUID()), ThingFormModel(desk: desk, id: UUID(), bag: nil),
                      TripFormModel(desk: desk, id: UUID())] as [any FormModel] {
            await model.load()
            #expect(!model.canSave || model.isNew)
        }
        let form = ItemFormModel(desk: desk, id: UUID())
        await form.load()
        #expect(form.state.failure?.title == "This is gone")
    }

    @Test func aScreenFollowsChangesMadeElsewhere() async throws {
        let desk = Stage.desk(), model = NowViewModel(desk: desk), watching = Task { await model.observe() }
        defer { watching.cancel() }
        #expect(await eventually { model.state.value != nil })
        try await desk.repository.update(SampleTrips.japanID) { $0.name = "Winter" }
        #expect(await eventually { model.state.value?.title == "Winter" })
    }

    @Test func aFormKeepsWhatIsTypedWhenOtherThingsChange() async throws {
        let desk = Stage.desk(), form = ItemFormModel(desk: desk, id: SampleTrips.placeID)
        await form.loadOnce()
        form.title = "Something else"
        await form.loadOnce()
        #expect(form.title == "Something else")
    }

    @Test func sheetsStackOnceEach() {
        let root = RootViewModel(desk: Stage.desk())
        root.show(.trips)
        root.show(.settings)
        root.show(.trips)
        #expect(root.sheets == [.trips, .settings])
        root.close(.trips)
        #expect(root.sheets == [.settings])
        root.tab = .pack
        root.open(SampleTrips.lisbonID)
        #expect(root.tab == .now && root.desk.chosen == SampleTrips.lisbonID)
    }

    @Test func aStagedAppearanceIsNotSaved() async throws {
        let desk = Stage.desk(), root = RootViewModel(desk: desk)
        await root.load()
        root.stage(.light)
        #expect(root.settings.appearance == .light)
        #expect(try await desk.repository.logbook().settings.appearance == .system)
    }
}

@MainActor
struct NowTests {
    private func now(_ time: FixedTime, trip: Trip = Stage.japan) -> NowContent { NowContent(trip: trip, now: time.now, zone: Stage.london) }

    @Test func beforehandItCountsDaysAndWhatIsLeft() {
        let content = now(Stage.time)
        #expect(content.headline.figure == "12" && content.headline.caption == "days to go")
        #expect(content.gyro.mood == .planning && content.clocks.isEmpty && content.tallies.isEmpty)
        #expect(content.todos.map(\.kind) == [.booking(SampleTrips.unbookedID), .paper(SampleTrips.id(1_003)), .bags])
        #expect(content.next?.title == "Train to Heathrow")
    }

    @Test func onTheWayTheBigTimeSaysWhatItIs() {
        let content = now(Stage.during)
        #expect(content.gyro.mood == .travelling)
        #expect(content.headline.figure == "11:03", "\(content.headline)")
        #expect(content.headline.caption == "Time to leave, 1 h 22 min from now")
        #expect(content.clocks.map(\.city) == ["Tokyo", "London"])
        #expect(content.next?.detail == "Today")
    }

    @Test func afterwardsItAddsUpAndRests() throws {
        let trip = Stage.japan, end = try #require(trip.end).date, content = now(FixedTime(now: end + 2 * 86_400, zone: Stage.london))
        #expect(content.gyro.mood == .home && content.tallies.count == 3 && content.todos.isEmpty)
        #expect(content.headline.caption == "days since you got back")
        #expect(now(FixedTime(now: end + 60, zone: Stage.london)).headline.figure == "Home")
    }

    @Test func everythingDoneBringsTheRingsIntoLine() {
        var trip = Stage.japan
        for index in trip.items.indices { trip.items[index].isBooked = true }
        for index in trip.papers.indices { trip.papers[index].isReady = true }
        for bag in trip.bags.indices { for index in trip.bags[bag].things.indices { trip.bags[bag].things[index].isPacked = true } }
        let content = now(Stage.time, trip: trip)
        #expect(content.gyro.mood == .aligned && content.todos.isEmpty)
        #expect(now(Stage.time, trip: Stage.trip([])).gyro.mood == .idle)
    }

    @Test func everyMoodIsReached() {
        // `lost` belongs to the error states, and the rest to a trip's own course.
        #expect(Set(Mood.allCases) == [.idle, .planning, .aligned, .travelling, .home, .lost])
        #expect(Set(Mood.allCases.map(\.spoken)).count == 5, "idle and planning stand still in the same way")
    }
}

@MainActor
struct PlanViewModelTests {
    @Test func movingCanBeUndone() async throws {
        let desk = Stage.desk(), model = PlanViewModel(desk: desk), item = try #require(Stage.japan.item(SampleTrips.placeID))
        await model.load()
        await model.move(item, byMinutes: 45)
        #expect(try await desk.repository.logbook().trip(SampleTrips.japanID)?.item(item.id) == item.moved(byMinutes: 45))
        #expect(model.desk.board.notice?.canUndo == true && model.desk.board.notice?.text.hasPrefix("\(item.title) moved to") == true)
        await model.desk.board.undo()
        #expect(try await desk.repository.logbook().trip(SampleTrips.japanID)?.item(item.id) == item)
        #expect(model.desk.board.notice == nil)
        await model.desk.board.undo()
        #expect(try await desk.repository.logbook() == Stage.samples, "undoing twice does nothing more")
    }

    @Test func aMoveThatCannotBeKeptSaysSo() async throws {
        let desk = Stage.desk(Stage.samples, .failingWrites), model = PlanViewModel(desk: desk), item = try #require(Stage.japan.item(SampleTrips.placeID))
        await model.load()
        await model.move(item, byMinutes: 45)
        #expect(model.desk.board.notice?.kind == .failed && model.desk.board.notice?.canUndo == false)
        #expect(try await desk.repository.logbook() == Stage.samples)
    }

    @Test func onlyTheNextThingIsNext() async throws {
        let model = PlanViewModel(desk: Stage.desk(time: Stage.during))
        await model.load()
        let content = try #require(model.state.value)
        let next = try #require(content.nextID)
        #expect(content.isUnderWay && Stage.japan.item(next)?.title == "Train to Kyoto")
        #expect(content.layout.y(at: content.now) != nil)
    }
}

@MainActor
struct PackViewModelTests {
    private func trip(_ desk: Desk) async throws -> Trip { try #require(try await desk.repository.logbook().trip(SampleTrips.japanID)) }

    @Test func packingTurnsTheInnerRing() async throws {
        let desk = Stage.desk(), model = PackViewModel(desk: desk)
        await model.load()
        let before = try #require(model.state.value), thing = try #require(before.bags[0].things.first { !$0.isPacked })
        await model.toggle(thing.id)
        await model.load()
        let after = try #require(model.state.value)
        #expect(after.packed.done == before.packed.done + 1 && after.gyro.packed > before.gyro.packed)
        #expect(GyroAttitude(after.gyro).angles.z != GyroAttitude(before.gyro).angles.z)
        await model.toggle(thing.id)
        #expect(try await trip(desk) == Stage.japan)
    }

    @Test func removingPutsBackWhereItWas() async throws {
        let desk = Stage.desk(), model = PackViewModel(desk: desk), thing = Stage.japan.bags[1].things[2]
        await model.load()
        await model.remove(thing)
        #expect(try await trip(desk).bags[1].things.contains(thing) == false)
        await model.desk.board.undo()
        #expect(try await trip(desk) == Stage.japan)
    }

    @Test func suggestionsGoInTheBiggestBagOrANewOne() async throws {
        let desk = Stage.desk(), model = PackViewModel(desk: desk)
        await model.load()
        await model.take([Packing.Suggestion(name: "Socks", count: 4)])
        #expect(try await trip(desk).bags[1].things.last?.name == "Socks")
        try await desk.repository.update(SampleTrips.japanID) { $0.bags = [] }
        await model.load()
        await model.take([Packing.Suggestion(name: "Socks", count: 4)])
        #expect(try await trip(desk).bags.map(\.name) == ["Bag"])
    }

    @Test func aThingCanChangeBags() async throws {
        let desk = Stage.desk(), form = ThingFormModel(desk: desk, id: SampleTrips.thingID, bag: nil), before = Readiness(Stage.japan).packed
        await form.load()
        #expect(form.name == "T-shirts" && form.count == 5 && form.bag == SampleTrips.bagID)
        form.bag = Stage.japan.bags[0].id
        form.setCount(0)
        #expect(await form.save())
        let after = try await trip(desk)
        #expect(after.bags[0].things.last?.name == "T-shirts" && after.bags[0].things.last?.count == 1)
        #expect(!after.bags[1].things.contains { $0.id == SampleTrips.thingID } && Readiness(after).packed == before)
    }

    @Test func aBagIsNamedAndRemovedWithWhatIsInIt() async throws {
        let desk = Stage.desk(), new = BagFormModel(desk: desk, id: nil), old = BagFormModel(desk: desk, id: SampleTrips.bagID)
        await new.load()
        #expect(!new.canSave)
        new.name = " Camera bag "
        #expect(await new.save())
        await old.load()
        #expect(old.count == 8)
        #expect(await old.delete())
        #expect(try await trip(desk).bags.map(\.name) == ["Carry-on", "Wash bag", "Camera bag"])
    }
}
