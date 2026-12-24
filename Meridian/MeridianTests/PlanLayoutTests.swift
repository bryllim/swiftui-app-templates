import Foundation
import Testing
@testable import Meridian

struct PlanLayoutTests {
    private let layout = PlanLayout(Stage.japan)

    private func entry(_ id: String, in layout: PlanLayout) throws -> PlanLayout.Entry { try #require(layout.entries.first { $0.id == id }, "no \(id)") }

    @Test func everythingPlannedIsOnThePageOnce() {
        for trip in Stage.samples.trips {
            let layout = PlanLayout(trip), ids = layout.entries.map(\.id)
            #expect(Set(ids).count == ids.count)
            for item in trip.items { #expect(ids.count { $0 == "item-\(item.id)" } == 1, "\(item.title)") }
        }
    }

    /// Whatever is moved wherever, nothing may vanish from the page.
    @Test func nothingFallsOffHoweverThingsOverlap() {
        for minutes in stride(from: -3_000, through: 6_000, by: 333) {
            for index in Stage.japan.items.indices {
                var trip = Stage.japan
                trip.items[index] = trip.items[index].moved(byMinutes: minutes)
                let ids = Set(PlanLayout(trip).entries.map(\.id))
                #expect(trip.items.allSatisfy { ids.contains("item-\($0.id)") }, "\(trip.items[index].title) by \(minutes)")
            }
        }
    }

    /// Dropped before a train has come in, a check-in after it once carried every day of the stay away with it.
    @Test func everyDayStaysHoweverThingsOverlap() {
        let days = PlanContent(trip: Stage.japan, now: Stage.time.now).days.map(\.day)
        for item in Stage.japan.items where !item.kind.isTravel && item.kind != .stay {
            for minutes in stride(from: -4_000, through: 4_000, by: 145) {
                var trip = Stage.japan
                trip.items = trip.items.map { $0.id == item.id ? item.moved(byMinutes: minutes) : $0 }
                guard trip.start == Stage.japan.start, trip.end == Stage.japan.end else { continue }
                #expect(PlanContent(trip: trip, now: Stage.time.now).days.map(\.day) == days, "\(item.title) by \(minutes)")
            }
        }
    }

    /// Two things at once lie beside each other on the ruler, and their words one under the other.
    @Test func wordsNeverLieOnWords() throws {
        let tea = try #require(Stage.japan.items.first { $0.title == "Tea in Uji" })
        for minutes in stride(from: -3_000, through: 2_500, by: 35) {
            var trip = Stage.japan
            trip.items = trip.items.map { $0.id == tea.id ? tea.moved(byMinutes: minutes) : $0 }
            let layout = PlanLayout(trip), rows = layout.entries.filter { if case .idle = $0.kind { false } else { true } }.sorted { $0.top < $1.top }
            for (a, b) in zip(rows, rows.dropFirst()) {
                #expect(b.top - a.top >= 43.9, "\(a.id) and \(b.id) with tea \(minutes) minutes later")
            }
            for item in trip.items {
                let entry = try entry("item-\(item.id)", in: layout), date = try #require(layout.date(at: entry.top + 0.001))
                #expect(abs(date.timeIntervalSince(item.start.date)) < 60, "\(item.title) is not at its hour")
            }
        }
    }

    @Test func daysAreGroupedByTheDateWhereYouAre() throws {
        let days = layout.entries.compactMap { entry -> (Day, String)? in if case .day(let day, let city) = entry.kind { (day, city) } else { nil } }
        #expect(days.map(\.0) == (0..<8).map { Day(2027, 1, 6) + $0 })
        #expect(days[0].1 == "London" && days[1].1 == "Tokyo")
        // It lands at 11:20 pm on Wednesday in London, which is Thursday morning in Tokyo.
        let flight = try entry("item-\(SampleTrips.flightID)", in: layout), thursday = try entry("day-\(Day(2027, 1, 7).number)", in: layout)
        #expect(flight.bottom <= thursday.top)
    }

    @Test func timeRunsDownThePageAndBack() throws {
        let start = try #require(Stage.japan.start).date, end = try #require(Stage.japan.end).date
        var last = -1.0
        for date in stride(from: start, through: end, by: 1_800) {
            let y = try #require(layout.y(at: date))
            #expect(y >= last)
            last = y
            #expect(abs(try #require(layout.date(at: y)).timeIntervalSince(date)) < 1)
        }
        #expect(layout.y(at: start - 60) == nil && layout.y(at: end + 60) == nil)
    }

    // MARK: Folding

    @Test func theFirstFourHoursAreToScaleAndTheRestIsFolded() {
        let metrics = PlanMetrics()
        #expect(metrics.height(hours: 2) == 48 && metrics.height(hours: 4) == 96)
        #expect(metrics.height(hours: 4.01) > metrics.height(hours: 3.9) * 0.8)
        // The sample flight takes about half of the 330 points it would to scale.
        #expect((140...175).contains(metrics.height(hours: 13.75)))
    }

    @Test func aFoldIsAlwaysMarked() throws {
        let flight = try #require(Stage.japan.item(SampleTrips.flightID)), entry = try entry("item-\(flight.id)", in: layout)
        let breaks = layout.breaks.filter { $0.item == flight.id }.map(\.y)
        #expect(breaks.count == 2 && breaks.allSatisfy { $0 > entry.top && $0 < entry.bottom })
        // Between the marks an hour is a third as tall as outside them.
        let open = try #require(layout.y(at: flight.start.date + 3_600)) - entry.top
        let middle = flight.start.date + flight.duration / 2, folded = try #require(layout.y(at: middle + 1_800)) - (try #require(layout.y(at: middle - 1_800)))
        #expect(abs(open - 24) < 0.01 && abs(folded - 8) < 0.01)
        #expect(!layout.breaks.contains { mark in mark.item.map { id in (Stage.japan.item(id)?.duration ?? 0) <= 4 * 3_600 } ?? false }, "something short is marked as folded")
    }

    @Test func longStretchesOfNothingAreShortAndMarked() {
        for entry in layout.entries {
            guard case .idle(let hours) = entry.kind else { continue }
            #expect(entry.height <= 62)
            #expect(layout.breaks.contains { $0.item == nil && $0.y > entry.top && $0.y < entry.bottom } == (hours > 4), "\(hours) h")
        }
    }

    @Test func aDayWithNothingPlannedStillHasItsPlace() throws {
        let trip = try #require(Stage.samples.trip(SampleTrips.patagoniaID)), entries = PlanLayout(trip).entries
        let free = entries.compactMap { if case .free(let day) = $0.kind { day } else { nil } }
        #expect(free.count >= 4)
        let dated = PlanLayout(Stage.trip([], leaves: Stage.today, returns: Stage.today + 2)).entries
        #expect(dated.count { if case .free = $0.kind { true } else { false } } == 3)
        #expect(PlanLayout(Stage.trip([])).entries.isEmpty)
    }

    // MARK: Two clocks

    @Test func aCrossingShowsBothClocksOnOneBar() throws {
        let flight = try #require(Stage.japan.item(SampleTrips.flightID)), crossing = try #require(layout.crossings.first { $0.id == flight.id })
        for tick in crossing.ticks {
            let date = try #require(layout.date(at: tick.y)), minute = Moment(date: date, zoneID: "Asia/Tokyo").minuteOfDay
            #expect(abs(Double(minute) - Double(tick.hour * 60)) < 2 || tick.hour == 0, "\(tick.hour) is drawn at \(minute)")
            #expect(tick.y >= crossing.top && tick.y <= crossing.bottom)
        }
        #expect(crossing.ticks.count == 14)
        #expect(crossing.suns.map(\.isRise) == [false, true], "it flies into the night and out of it")
    }

    @Test func aTrainAtHomeHasOneClock() {
        #expect(!layout.crossings.contains { $0.id == SampleTrips.trainID })
        #expect(layout.crossings.count == 2, "Seoul keeps Tokyo's clock")
    }

    @Test func nightIsBehindTheNight() throws {
        func light(_ day: Int, _ hour: Int) throws -> Double {
            let y = try #require(layout.y(at: Stage.moment(hour, 0, "tokyo", day: day).date))
            return layout.daylight[Int(y / PlanLayout.daylightStep)]
        }
        #expect(try light(2, 11) > 0.9)
        #expect(try light(2, 21) < 0.1)
    }

    // MARK: Moving things

    @Test func draggingMovesInStepsAndKeepsTheLength() throws {
        let content = PlanContent(trip: Stage.japan, now: Stage.time.now), garden = try #require(Stage.japan.item(SampleTrips.id(105)))
        #expect(garden.kind == .place)
        // Two hours and a half long, 24 points an hour.
        #expect(content.minutes(moving: garden, by: 24) == 60)
        #expect(content.minutes(moving: garden, by: 0.5) == 0)
        for distance in stride(from: -200.0, through: 200, by: 7) { #expect(content.minutes(moving: garden, by: distance) % 5 == 0) }
        #expect(content.minutes(moving: garden, by: 1e9) > 0, "off the page it stays at the end")
        let moved = garden.moved(byMinutes: 60)
        #expect(moved.duration == garden.duration && moved.start.minuteOfDay == 11 * 60)
    }

    // MARK: The day ruler

    @Test func everyDayOnTheRulerLeadsToItsHeading() throws {
        let content = PlanContent(trip: Stage.japan, now: Stage.time.now)
        #expect(content.days.count == 8)
        for day in content.days {
            let top = try #require(content.top(of: day.day))
            #expect(content.day(at: top) == day.day)
            #expect(content.day(at: top - 1) != day.day || day == content.days.first)
        }
    }

    @Test func largerTextMakesRoomForItself() throws {
        let usual = PlanLayout(Stage.japan), large = PlanLayout(Stage.japan, metrics: PlanMetrics(scale: 2, isStacked: true))
        #expect(large.height > usual.height * 1.8)
        for entry in large.entries { if case .item = entry.kind { #expect(entry.height >= 54 * 2 * 1.75) } }
    }

    // MARK: A time for something new

    @Test func aNewThingStartsWhereThereIsRoom() throws {
        for day in 0..<8 {
            let opening = Stage.japan.opening(on: Day(2027, 1, 6) + day), end = opening.date + 5_400
            #expect(!Stage.japan.items.contains { $0.kind != .stay && $0.start.date < end && $0.end.date > opening.date }, "day \(day)")
            #expect((600...1_200).contains(opening.minuteOfDay), "day \(day) at \(opening.minuteOfDay)")
        }
        #expect(Stage.trip([]).opening(on: Day(2027, 1, 6)).day == Day(2027, 1, 6))
    }
}
