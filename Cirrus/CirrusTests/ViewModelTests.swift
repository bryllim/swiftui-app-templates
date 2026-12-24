import Foundation
import Testing
@testable import Cirrus

private let now = Date(timeIntervalSince1970: 1_798_200_000)
private let three = [SamplePlaces.lisbon, SamplePlaces.singapore, SamplePlaces.capeTown]

@MainActor
struct HomeViewModelTests {
    private func model(_ repository: MockAtlasRepository = MockAtlasRepository(Atlas(places: three)), _ provider: any ForecastProvider = MockForecastProvider()) -> HomeViewModel {
        HomeViewModel(repository: repository, provider: provider, time: FixedTime(now: now), locale: american)
    }

    @Test func loadsTheOpenPlace() async {
        let model = model(MockAtlasRepository(Atlas(places: three, openID: "singapore")))
        #expect(model.state == .loading)
        await model.load()
        #expect(model.state.value?.place.id == "singapore")
        #expect(model.reading(at: now)?.sentence.isEmpty == false)
    }

    @Test func noPlacesIsEmpty() async {
        let model = model(MockAtlasRepository(Atlas()))
        await model.load()
        #expect(model.state == .empty)
    }

    @Test func aFailureWithNothingKeptSaysNothingIsLostAndRetryRecovers() async throws {
        let model = model(MockAtlasRepository(Atlas(places: three)), provider(failingFor: 0.05))
        await model.load()
        guard case .failed(let failure) = model.state else { return #expect(Bool(false), "should have failed") }
        #expect(failure.message.contains("safe"))
        try await Task.sleep(for: .milliseconds(80))
        await model.load()
        #expect(model.state.value != nil)
    }

    private func provider(failingFor seconds: Double) -> MockForecastProvider { MockForecastProvider(behaviour: .failingUntil(Date().addingTimeInterval(seconds))) }

    @Test func olderWeatherIsShownWithItsAge() async {
        let old = SampleForecastProvider.make(for: SamplePlaces.lisbon, now: now.addingTimeInterval(-1200))
        let model = model(MockAtlasRepository(Atlas(places: three), last: old), provider(failingFor: 1000))
        await model.load()
        #expect(model.state.value == old)
        #expect(model.staleness == "20 minutes old")
    }

    @Test func theLastPlaceAskedForWins() async throws {
        let repository = MockAtlasRepository(Atlas(places: three)), provider = LateProvider(), model = model(repository, provider)
        let first = Task { await model.load() }
        while await provider.asked.isEmpty { await Task.yield() }
        try await repository.update { $0.openID = "cape-town" }
        let second = Task { await model.load() }
        while await provider.asked.count < 2 { await Task.yield() }
        await provider.answer("cape-town")
        await second.value
        await provider.answer("lisbon")
        await first.value
        #expect(model.state.value?.place.id == "cape-town")
    }

    @Test func travellingStaysInsideTheForecast() async throws {
        let model = model()
        await model.load()
        let forecast = try #require(model.state.value)
        model.travel(to: now.addingTimeInterval(1e9))
        #expect(model.shown == forecast.end)
        model.travel(to: now.addingTimeInterval(-1e9))
        #expect(model.shown == forecast.start)
        model.returnToNow()
        #expect(model.isNow && model.shown == now)
        model.step(1)
        #expect(model.shown > now && model.shown <= now.addingTimeInterval(3600))
        model.visit(now.addingTimeInterval(3 * 86_400))
        #expect(SamplePlaces.lisbon.calendar.component(.hour, from: model.shown) == 12)
        model.visit(now)
        #expect(model.isNow)
    }
}

@MainActor
struct PlacesViewModelTests {
    private func model(_ repository: MockAtlasRepository, _ provider: any ForecastProvider = MockForecastProvider()) -> PlacesViewModel {
        PlacesViewModel(repository: repository, provider: provider, time: FixedTime(now: now), locale: american)
    }

    private func loaded(_ atlas: Atlas = Atlas(places: three)) async -> (PlacesViewModel, MockAtlasRepository) {
        let repository = MockAtlasRepository(atlas), model = model(repository)
        await model.load()
        return (model, repository)
    }

    @Test func everyRowGetsItsOwnWeather() async {
        let (model, _) = await loaded()
        #expect(model.rows.map(\.id) == three.map(\.id))
        #expect(model.rows.allSatisfy { $0.forecast?.place.id == $0.id })
        #expect(model.rows.map(\.isOpen) == [true, false, false])
    }

    @Test func oneFailureLeavesTheOthersAlone() async {
        let model = model(MockAtlasRepository(Atlas(places: three)), MockForecastProvider(unreachable: ["singapore"]))
        await model.load()
        #expect(model.rows.map { $0.weather == .failed } == [false, true, false])
        #expect(model.sentence(model.rows[1]) == "The weather did not arrive")
    }

    @Test func orderIsKept() async throws {
        let (model, repository) = await loaded()
        model.move("cape-town", to: 0)
        #expect(try await repository.atlas().places.map(\.id) == three.map(\.id), "nothing is saved while a finger is down")
        await model.keepOrder()
        #expect(try await repository.atlas().places.map(\.id) == ["cape-town", "lisbon", "singapore"])
        await model.nudge("cape-town", by: 1)
        #expect(try await repository.atlas().places.map(\.id) == ["lisbon", "cape-town", "singapore"])
        await model.nudge("lisbon", by: -1)
        #expect(model.rows.first?.id == "lisbon")
    }

    @Test func deletingCanBeUndone() async throws {
        let (model, repository) = await loaded(Atlas(places: three, openID: "singapore"))
        #expect(await model.delete("singapore"))
        #expect(model.removed?.id == "singapore")
        #expect(try await repository.atlas().open?.id == "lisbon")
        await model.undo()
        #expect(model.rows.map(\.id) == three.map(\.id))
        #expect(model.rows.map(\.isOpen) == [false, true, false], "it is open again")
        #expect(model.removed == nil && model.rows[1].forecast != nil)
    }

    @Test func undoDoesNotTakeSomeoneAwayFromAPlaceOpenedSince() async {
        let (model, _) = await loaded(Atlas(places: three, openID: "singapore"))
        await model.delete("singapore")
        #expect(await model.open("cape-town"))
        await model.undo()
        #expect(model.rows.first { $0.isOpen }?.id == "cape-town")
    }

    @Test func deletingTheLastPlaceLeavesAnEmptyPage() async {
        let (model, _) = await loaded(Atlas(places: [SamplePlaces.lisbon]))
        model.isArranging = true
        await model.delete("lisbon")
        #expect(model.state == .empty && !model.isArranging)
        await model.undo()
        #expect(model.rows.count == 1)
    }

    @Test func aFailedSavePutsEverythingBackAndSaysSo() async {
        let model = model(MockAtlasRepository(Atlas(places: three), failsWriting: true))
        await model.load()
        #expect(await model.delete("lisbon") == false)
        #expect(model.rows.count == 3 && model.removed == nil && model.notice != nil)
        model.move("lisbon", to: 2)
        await model.keepOrder()
        #expect(model.rows.map(\.id) == three.map(\.id))
        #expect(await model.open("singapore") == false)
    }

    @Test func aFailedLoadRecovers() async throws {
        let model = model(MockAtlasRepository(Atlas(places: three), failsReadingUntil: Date().addingTimeInterval(0.05)))
        await model.load()
        guard case .failed = model.state else { return #expect(Bool(false), "should have failed") }
        try await Task.sleep(for: .milliseconds(80))
        await model.load()
        #expect(model.rows.count == 3)
    }

    @Test func clocksAreThoseOfThePlace() async throws {
        let (model, _) = await loaded()
        #expect(model.clock(model.rows[0]) == "12:00\u{A0}pm" && model.clock(model.rows[1]) == "8:00\u{A0}pm")
    }
}

/// Dragging a strip, through closures made before anything moved, as a gesture's are.
@MainActor
struct PlaceDragTests {
    private func setUp() async -> (PlacesViewModel, MockAtlasRepository, PlaceDrag) {
        let repository = MockAtlasRepository(Atlas(places: three))
        let model = PlacesViewModel(repository: repository, provider: MockForecastProvider(), time: FixedTime(now: now), locale: american)
        await model.load()
        return (model, repository, PlaceDrag(model: model, id: "lisbon", height: 150))
    }

    @Test func aDragStartedLongAgoSavesWhereItEnded() async throws {
        let (model, repository, drag) = await setUp(), start = drag.top
        let changed = { (moved: Double) in drag.follow(from: start, moved: moved) }, ended = { (moved: Double) in await drag.end(from: start, moved: moved) }
        for moved in stride(from: 0.0, through: 300, by: 10) { changed(moved) }
        #expect(model.rows.map(\.id) == ["singapore", "cape-town", "lisbon"])
        await ended(300)
        #expect(try await repository.atlas().places.map(\.id) == ["singapore", "cape-town", "lisbon"])
    }

    @Test func theLastValueCountsEvenIfNoStepReportedIt() async throws {
        let (_, repository, drag) = await setUp()
        await drag.end(from: 0, moved: 160)
        #expect(try await repository.atlas().places.map(\.id) == ["singapore", "lisbon", "cape-town"])
    }

    @Test func comingBackChangesNothingAndTheEndsHold() async throws {
        let (model, repository, drag) = await setUp()
        drag.follow(from: 0, moved: 5000)
        #expect(model.rows.last?.id == "lisbon")
        drag.follow(from: 0, moved: -5000)
        await drag.end(from: 0, moved: 20)
        #expect(try await repository.atlas().places.map(\.id) == three.map(\.id))
    }

    @Test func liftingAfterASwipeIsNotATap() {
        let swipes = SwipeGuard(), allowsTap = { (at: ContinuousClock.Instant) in swipes.allowsTap(at: at) }, end = ContinuousClock.now
        #expect(allowsTap(end))
        swipes.moved()
        #expect(!allowsTap(end + .seconds(5)), "still down, however long")
        swipes.ended(at: end)
        #expect(!allowsTap(end + .milliseconds(50)))
        #expect(allowsTap(end + .milliseconds(400)))
    }
}

@MainActor
struct SearchViewModelTests {
    private func model(_ atlas: Atlas = Atlas(places: three), fails: Bool = false, writes: Bool = true) async -> (SearchViewModel, MockAtlasRepository) {
        let repository = MockAtlasRepository(atlas, failsWriting: !writes)
        let model = SearchViewModel(catalogue: MockCityList(failsUntil: fails ? .distantFuture : .distantPast), repository: repository, time: FixedTime(now: now), locale: american)
        await model.load()
        return (model, repository)
    }

    @Test func everythingIsListedBeforeTyping() async {
        let (model, _) = await model()
        #expect(model.state.value?.count == CityList.bundled.count)
        #expect(model.followed == Set(three.map(\.id)))
    }

    @Test(arguments: [("sao", "São Paulo"), ("REYK", "Reykjavík"), ("  lis ", "Lisbon"), ("cape town", "Cape Town"), ("lisbon portugal", "Lisbon"), ("montreal", "Montréal")])
    func findsCitiesHoweverTheyAreTyped(_ typed: String, _ expected: String) async {
        let (model, _) = await model()
        model.query = typed
        #expect(model.state.value?.first?.name == expected)
    }

    @Test func countriesCountButCitiesComeFirst() async throws {
        let (model, _) = await model()
        model.query = "si"
        #expect(try #require(model.state.value).first?.name == "Singapore")
        model.query = "japan"
        #expect(model.state.value?.contains { $0.name == "Tokyo" } == true)
    }

    @Test func nothingFoundIsEmptyAndClearingBringsAllBack() async {
        let (model, _) = await model()
        model.query = "atlantis"
        #expect(model.state == .empty)
        model.query = ""
        #expect(model.state.value?.count == model.count)
    }

    @Test func choosingAddsOnceAndOpens() async throws {
        let (model, repository) = await model()
        model.query = "tokyo"
        let tokyo = try #require(model.state.value?.first)
        #expect(await model.choose(tokyo))
        #expect(await model.choose(tokyo))
        let atlas = try await repository.atlas()
        #expect(atlas.places.map(\.id) == three.map(\.id) + ["tokyo"] && atlas.open?.id == "tokyo")
    }

    @Test func failuresAreSaid() async {
        let (missing, _) = await model(fails: true)
        guard case .failed(let failure) = missing.state else { return #expect(Bool(false), "should have failed") }
        #expect(failure.message.contains("safe"))
        let (unwritable, _) = await model(writes: false)
        #expect(await unwritable.choose(SamplePlaces.reykjavik) == false)
        #expect(unwritable.notice?.contains("could not be added") == true)
    }
}

@MainActor
struct SettingsViewModelTests {
    private func model(_ repository: MockAtlasRepository) async -> SettingsViewModel {
        let model = SettingsViewModel(repository: repository, provider: MockForecastProvider(), time: FixedTime(now: now), locale: american)
        await model.load()
        return model
    }

    @Test func aChoiceIsKeptAndTheExampleFollows() async throws {
        let repository = MockAtlasRepository(Atlas(places: three)), model = await model(repository), before = model.state.value?.sample
        var told = 0
        model.onChange = { told += 1 }
        let other: TemperatureUnit = model.state.value?.units.temperature == .celsius ? .fahrenheit : .celsius
        await model.set(\.temperature, to: other)
        await model.set(\.temperature, to: other)
        #expect(told == 1)
        #expect(try await repository.atlas().units.temperature == other)
        #expect(model.state.value?.sample != nil && model.state.value?.sample != before)
    }

    @Test func aFailedChoiceGoesBack() async {
        let model = await model(MockAtlasRepository(Atlas(places: three), failsWriting: true)), before = model.state.value
        await model.set(\.rain, to: before?.units.rain == .inches ? .millimetres : .inches)
        #expect(model.state.value == before && model.notice != nil)
    }

    @Test func unitsWorkWithoutAnyPlaces() async {
        let model = await model(MockAtlasRepository(Atlas()))
        #expect(model.state.value != nil && model.state.value?.sample == nil)
    }
}
