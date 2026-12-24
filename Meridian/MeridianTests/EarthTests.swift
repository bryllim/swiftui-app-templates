import Foundation
import Testing
@testable import Meridian

/// Checked against published figures, not against what the code says.
struct EarthTests {
    private func kilometres(_ a: String, _ b: String) throws -> Double {
        GreatCircle(from: try #require(Atlas.place(a)).point, to: try #require(Atlas.place(b)).point).kilometres
    }

    /// Great-circle distances between airports, as flight planners give them. The last figure is what may differ.
    @Test(arguments: [("LHR", "JFK", 5_540.0), ("LHR", "HND", 9_590), ("SYD", "SCL", 11_340), ("KIX", "ICN", 860), ("LHR", "SCL", 11_660)])
    func distancesMatchPublishedOnes(from: String, to: String, expected: Double) throws {
        let found = try kilometres(from, to)
        #expect(abs(found - expected) < expected * 0.006, "\(from) to \(to) is \(found)")
        #expect(abs(found - (try kilometres(to, from))) < 1e-6)
    }

    @Test func aQuarterOfTheEquatorIsAQuarterOfTheWayRound() {
        let way = GreatCircle(from: GeoPoint(latitude: 0, longitude: 0), to: GeoPoint(latitude: 0, longitude: 90))
        #expect(abs(way.kilometres - 6_371.0088 * .pi / 2) < 1e-6)
        let middle = way.point(at: 0.5)
        #expect(abs(middle.latitude) < 1e-9 && abs(middle.longitude - 45) < 1e-9)
    }

    @Test func theEndsOfAWayAreItsEnds() throws {
        let a = try #require(Atlas.place("LHR")).point, b = try #require(Atlas.place("HND")).point, way = GreatCircle(from: a, to: b)
        for (share, end) in [(0.0, a), (1.0, b)] {
            let point = way.point(at: share)
            #expect(abs(point.latitude - end.latitude) < 1e-6 && abs(point.longitude - end.longitude) < 1e-6)
        }
        // London to Tokyo the short way goes far north of both.
        #expect(way.point(at: 0.5).latitude > 65)
    }

    @Test func aWayOverTheDateLineStaysOverThePacific() throws {
        let way = GreatCircle(from: try #require(Atlas.place("SYD")).point, to: try #require(Atlas.place("SCL")).point)
        for share in stride(from: 0.0, through: 1, by: 0.05) {
            let longitude = way.point(at: share).longitude
            #expect(longitude > 150 || longitude < -70, "\(longitude) is not over the Pacific")
        }
    }

    @Test func goingNowhereIsNoDistance() {
        let here = GeoPoint(latitude: 51, longitude: 0), way = GreatCircle(from: here, to: here)
        #expect(way.kilometres == 0 && way.point(at: 0.5) == here)
    }

    // MARK: The sun

    /// The June and December solstices and the March equinox of 2026, in universal time.
    @Test func theSunIsOverheadWhereTheSeasonsSay() {
        #expect(abs(Sunlight(at: Day(2026, 6, 21).at(8, 25, in: .gmt)).overhead.latitude - 23.44) < 0.02)
        #expect(abs(Sunlight(at: Day(2026, 12, 21).at(20, 50, in: .gmt)).overhead.latitude + 23.44) < 0.02)
        #expect(abs(Sunlight(at: Day(2026, 3, 20).at(14, 46, in: .gmt)).overhead.latitude) < 0.02)
    }

    /// Noon by the sun at Greenwich drifts by up to a quarter of an hour, which is four degrees.
    @Test func theSunIsNearGreenwichAtNoon() {
        for month in 1...12 { #expect(abs(Sunlight(at: Day(2026, month, 15).at(12, in: .gmt)).overhead.longitude) < 4.3) }
        #expect(abs(abs(Sunlight(at: Day(2026, 6, 15).at(0, in: .gmt)).overhead.longitude) - 180) < 4.3)
    }

    /// Almanac times for London on 21 June 2026 and 6 January 2027, to within two minutes.
    @Test(arguments: [(Day(2026, 6, 21), 283, 1_282), (Day(2027, 1, 6), 485, 968)])
    func sunriseAndSunsetMatchTheAlmanac(day: Day, rise: Int, set: Int) throws {
        let place = GeoPoint(latitude: 51.507, longitude: -0.128)
        let changes = Daylight.changes(from: day.at(0, in: Stage.london), to: (day + 1).at(0, in: Stage.london)) { _ in place }
        #expect(changes.map(\.isRise) == [true, false])
        let minutes = changes.map { Moment(date: $0.date, zoneID: Stage.london.identifier).minuteOfDay }
        #expect(abs(minutes[0] - rise) <= 2 && abs(minutes[1] - set) <= 2, "\(minutes)")
    }

    @Test func theFarNorthHasDaysWithoutSunrise() {
        let north = GeoPoint(latitude: 78, longitude: 15)
        for day in [Day(2026, 6, 21), Day(2026, 12, 21)] {
            #expect(Daylight.changes(from: day.at(0, in: .gmt), to: (day + 1).at(0, in: .gmt)) { _ in north }.isEmpty)
        }
    }

    @Test func theSampleFlightIsMostlyInTheDark() throws {
        let flight = try #require(Stage.japan.item(SampleTrips.flightID))
        let dark = Daylight.darkness(from: flight.start.date, to: flight.end.date, along: flight)
        #expect(dark > flight.duration * 0.6 && dark < flight.duration)
    }

    // MARK: The atlas

    @Test func everyPlaceIsRealEnoughToUse() {
        #expect(Atlas.places.count > 200)
        #expect(Set(Atlas.places.map(\.id)).count == Atlas.places.count, "two places share a name")
        for place in Atlas.places {
            #expect(TimeZone(identifier: place.zoneID) != nil, "\(place.id) has no clock")
            #expect((-90...90).contains(place.point.latitude) && (-180...180).contains(place.point.longitude))
            // A clock can be hours from the sun's, but not half a day, or a sign is wrong.
            let sun = place.point.longitude / 15, clock = Double(place.zone.secondsFromGMT(for: Day(2026, 1, 15).noon)) / 3_600
            let gap = abs((sun - clock + 36).truncatingRemainder(dividingBy: 24) - 12)
            #expect(gap < 4, "\(place.id) keeps a clock \(gap) hours from the sun")
        }
    }

    @Test func searchFindsCodesWordsAndAccents() {
        #expect(Atlas.search("hnd").first?.id == "HND")
        #expect(Atlas.search("LIS").first?.id == "LIS")
        #expect(Atlas.search("york").contains { $0.city == "New York" })
        #expect(Atlas.search("japan").allSatisfy { $0.country == "Japan" } && !Atlas.search("japan").isEmpty)
        #expect(Atlas.search("  ").isEmpty && Atlas.search("zzzz").isEmpty)
    }
}
