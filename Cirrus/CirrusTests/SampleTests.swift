import Foundation
import Testing
@testable import Cirrus

struct SampleTests {
    private let now = Date(timeIntervalSince1970: 1_798_200_000)

    private func matters(_ place: Place, hours: ClosedRange<Double>) throws -> Set<Conditions.Matter> {
        let midnight = place.calendar.startOfDay(for: now), forecast = SampleForecastProvider.make(for: place, now: now)
        return Set(forecast.hours(from: midnight.addingTimeInterval(hours.lowerBound * 3600), to: midnight.addingTimeInterval(hours.upperBound * 3600)).map(\.conditions.matter))
    }

    @Test func theFirstPlaceHasBrokenCloudTodayAndRainTomorrow() throws {
        #expect(try matters(SamplePlaces.lisbon, hours: 9...16) == [.broken])
        #expect(try matters(SamplePlaces.lisbon, hours: 0...24).isDisjoint(with: [.rain, .snow, .storm, .fog]))
        #expect(try matters(SamplePlaces.lisbon, hours: 37...40) == [.rain])
    }

    @Test func theOthersShowStormSnowFogAndClear() throws {
        #expect(try matters(SamplePlaces.singapore, hours: 8...20) == [.storm])
        #expect(try matters(SamplePlaces.reykjavik, hours: 4...20) == [.snow])
        #expect(try matters(SamplePlaces.sanFrancisco, hours: 4...20) == [.fog])
        #expect(try matters(SamplePlaces.capeTown, hours: 0...24) == [.clear])
    }

    @Test func snowFallsWhereverItIsWinter() throws {
        #expect(SamplePlaces.all(on: try instant("2026-01-10T12:00:00Z")).contains(SamplePlaces.reykjavik))
        #expect(SamplePlaces.all(on: try instant("2026-07-10T12:00:00Z")).contains(SamplePlaces.ushuaia))
    }

    @Test func askingTwiceGivesTheSameWeather() throws {
        let tokyo = try #require(CityList.bundled.first { $0.id == "tokyo" })
        let a = SampleForecastProvider.make(for: tokyo, now: now), b = SampleForecastProvider.make(for: tokyo, now: now.addingTimeInterval(5 * 3600))
        #expect(a == SampleForecastProvider.make(for: tokyo, now: now))
        // Five hours later the hours that both know about still agree.
        for (i, hour) in b.hours.prefix(200).enumerated() {
            #expect(abs(hour.cloud - a.hours[i + 5].cloud) < 1e-9 && abs(hour.rain - a.hours[i + 5].rain) < 1e-9)
        }
    }

    @Test func everyCityHasBelievableWeather() {
        for city in CityList.bundled {
            let forecast = SampleForecastProvider.make(for: city, now: now)
            #expect(forecast.hours.count == SampleForecastProvider.hoursBack + SampleForecastProvider.hoursAhead + 1)
            for c in forecast.hours {
                #expect(c.temperature > -55 && c.temperature < 52, "\(city.name) \(c.temperature)")
                #expect((0...1).contains(c.cloud) && (0...1).contains(c.fog) && (0...1).contains(c.chance) && (0...1).contains(c.humidity) && c.rain >= 0 && c.wind >= 0)
                #expect(c.rain == 0 || c.cloud > 0.8, "rain out of an open sky in \(city.name)")
                #expect((c.fall == .none) == (c.rain == 0))
            }
        }
    }

    @Test func theCityListIsSound() {
        let cities = CityList.bundled
        #expect(cities.count >= 200)
        #expect(Set(cities.map(\.id)).count == cities.count)
        for city in cities {
            #expect(TimeZone(identifier: city.zone) != nil, "\(city.name) has no zone")
            #expect(abs(city.latitude) <= 90 && abs(city.longitude) <= 180 && !city.region.isEmpty)
            // A clock is never far from the sun: at most four hours, even in the west of China.
            let solar = city.longitude / 15, clock = Double(city.timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: 1_798_200_000))) / 3600
            var gap = abs(solar - clock)
            if gap > 12 { gap = 24 - gap }
            #expect(gap < 4, "\(city.name) is \(gap) hours from its sun")
        }
        for place in SamplePlaces.known { #expect(cities.contains { $0.id == place.id }, "\(place.name) is missing") }
    }
}
