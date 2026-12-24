import Foundation
import Testing
@testable import Cirrus

/// Known values, so a slip in the astronomy shows up here before it shows up in the sky.
struct CelestialTests {
    @Test func sunIsWhereThePublishedExamplePutsIt() throws {
        // The worked example of the NREL solar position algorithm: Golden, Colorado, 17 October 2003.
        let sun = Celestial.sun(at: try instant("2003-10-17T19:30:30Z"), latitude: 39.742476, longitude: -105.1786)
        #expect(abs(sun.height - 39.888) < 0.05)
        #expect(abs(sun.azimuth - 194.340) < 0.05)
    }

    @Test func sunStandsOverheadAtTheTropicOnMidsummerNoon() throws {
        #expect(Celestial.sun(at: try instant("2026-06-21T12:02:00Z"), latitude: 23.44, longitude: 0).height > 89.4)
    }

    @Test func sunRisesDueEastAtTheEquinox() throws {
        let place = Place(id: "e", name: "", region: "", latitude: 0, longitude: 0, zone: "UTC")
        let rise = try #require(SunTimes(on: try instant("2026-03-20T12:00:00Z"), place: place).rise)
        #expect(abs(rise.timeIntervalSince(try instant("2026-03-20T06:04:00Z"))) < 120)
        #expect(abs(Celestial.sun(at: rise, latitude: 0, longitude: 0).azimuth - 90) < 0.5)
    }

    @Test(arguments: [("2026-06-21T12:00:00Z", 16.0 + 38 / 60.0), ("2026-12-21T12:00:00Z", 7.0 + 50 / 60.0)])
    func londonHasTheDayLengthOfTheAlmanac(_ day: String, _ hours: Double) throws {
        let london = Place(id: "london", name: "London", region: "", latitude: 51.5074, longitude: -0.1278, zone: "Europe/London")
        #expect(abs(SunTimes(on: try instant(day), place: london).daylight / 3600 - hours) < 0.05)
    }

    @Test func midnightSunAndPolarNight() throws {
        let tromso = Place(id: "t", name: "", region: "", latitude: 69.65, longitude: 18.96, zone: "Europe/Oslo")
        #expect(abs(SunTimes(on: try instant("2026-06-21T12:00:00Z"), place: tromso).daylight - 86_400) < 1)
        #expect(SunTimes(on: try instant("2026-12-21T12:00:00Z"), place: tromso).daylight < 1)
    }

    @Test(arguments: ["2000-01-06T18:14:00Z", "2024-04-08T18:21:00Z", "2026-08-12T17:37:00Z"])
    func moonIsNewWhenTheAlmanacSaysSo(_ date: String) throws {
        let phase = Celestial.moonPhase(at: try instant(date))
        #expect(min(phase, 1 - phase) < 0.004)
        #expect(Celestial.moonlit(phase: phase) < 0.001)
    }

    @Test(arguments: ["2026-03-03T11:38:00Z", "2025-09-07T18:09:00Z"])
    func moonIsFullWhenTheAlmanacSaysSo(_ date: String) throws {
        #expect(abs(Celestial.moonPhase(at: try instant(date)) - 0.5) < 0.004)
    }

    /// Two formulas for how air bends light meet a degree under the horizon, and have to agree there.
    @Test func theSunNeverHops() throws {
        let start = try instant("2026-06-21T03:30:00Z")
        var last: Double?
        for minute in 0..<1440 {
            let height = Celestial.sun(at: start.addingTimeInterval(Double(minute) * 60), latitude: 38.7, longitude: -9.1).height
            if let last { #expect(abs(height - last) < 0.27, "it hops \(height - last) at minute \(minute)") }
            last = height
        }
    }

    @Test func ultravioletFollowsTheSunAndCloud() {
        #expect(Ultraviolet.index(sun: -5, cloud: 0) == 0)
        #expect(Ultraviolet.index(sun: 90, cloud: 0) > 11)
        #expect(Ultraviolet.index(sun: 60, cloud: 1) < Ultraviolet.index(sun: 60, cloud: 0) / 2)
    }
}
