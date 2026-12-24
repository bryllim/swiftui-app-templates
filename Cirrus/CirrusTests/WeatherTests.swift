import Foundation
import Testing
@testable import Cirrus

struct OutlineTests {
    typealias Matter = Conditions.Matter

    private func sentence(_ matters: [Matter], at clock: String = "09:00", locale: Locale = american) throws -> String {
        let start = try instant("2026-06-10T\(clock):00Z")
        return Outline(forecast: .made(matters, from: start), wording: Wording(zone: .gmt, locale: locale)).sentence(at: start).replacingOccurrences(of: "\u{A0}", with: " ")
    }

    @Test(arguments: [
        (Matter.clear, "Clear and dry all day"), (.some, "Some cloud, dry all day"), (.broken, "Broken cloud, dry all day"), (.cloud, "Grey but dry all day"),
        (.fog, "Fog all day"), (.rain, "Rain all day"), (.snow, "Snow all day"), (.storm, "Thunder and rain all day")
    ])
    func steadyWeatherIsNamed(_ matter: Matter, _ expected: String) throws { #expect(try sentence([matter]) == expected) }

    @Test func cloudAtNightIsNeverCalledClear() throws {
        #expect(try sentence([.some], at: "23:00") == "Some cloud, dry all night")
        #expect(try sentence([.clear], at: "18:00") == "Clear and dry all evening")
    }

    @Test func rainToComeIsTheNews() throws {
        #expect(try sentence([.some, .some, .some, .some, .cloud, .rain]).hasPrefix("Rain from about "))
        #expect(try sentence([.some, .some, .rain, .rain, .rain, .some]).contains(", easing by "))
        #expect(try sentence([.some, .some, .rain, .storm, .storm, .some]).hasPrefix("Thunder and rain from about "))
    }

    @Test func rainNowSaysWhenItEnds() throws {
        #expect(try sentence([.rain, .rain, .rain, .rain, .some]).hasPrefix("Rain until about "))
        #expect(try sentence([.rain, .rain, .some, .some, .some, .rain]).contains(", and again from "))
    }

    @Test func aLittleMoreCloudIsNotNews() throws { #expect(try sentence([.clear, .clear, .some]) == "Clear and dry all day") }

    @Test func changesOfSkyAreToldFromWhereTheyStart() throws {
        #expect(try sentence([.clear, .clear, .clear, .cloud]).hasPrefix("Clear until about "))
        #expect(try sentence([.some, .some, .some, .cloud]).hasPrefix("Some cloud, closing in by about "))
        #expect(try sentence([.broken, .broken, .broken, .clear]).hasPrefix("Broken cloud, clearing by about "))
        #expect(try sentence([.cloud, .cloud, .cloud, .clear]).hasPrefix("Grey, clearing by about "))
        #expect(try sentence([.fog, .fog, .fog, .clear]).hasPrefix("Fog until about "))
        #expect(try sentence([.clear, .clear, .clear, .fog]).hasPrefix("Dry, with fog from about "))
    }

    /// The same shower must be told the same way at whichever minute the app is opened.
    @Test func theHourOfAChangeStaysPut() throws {
        let start = try instant("2026-06-10T09:00:00Z"), outline = Outline(forecast: .made([.some, .some, .some, .some, .some, .rain], from: start), wording: Wording(zone: .gmt, locale: american))
        let said = Set(stride(from: 0, to: 7200, by: 600).map { outline.sentence(at: start.addingTimeInterval($0)) })
        #expect(said.count == 1)
    }

    /// From two in the afternoon until past the next midnight, for a change on the next morning. Weather blends from hour to hour, so some changes
    /// begin half an hour before the first hour that is wholly new.
    @Test func anHourOfTheNextDayIsCalledTomorrow() throws {
        let start = try instant("2026-06-10T14:00:00Z"), change = 20
        for (before, after, said) in [(Matter.some, Matter.rain, "Rain from about 9:30 am"), (.rain, .some, "Rain until about 10 am"), (.some, .cloud, "Some cloud, closing in by about 10 am"),
                                      (.clear, .cloud, "Clear until about 10 am"), (.broken, .clear, "Broken cloud, clearing by about 10 am"), (.cloud, .clear, "Grey, clearing by about 9:30 am"),
                                      (.fog, .clear, "Fog until about 10 am"), (.clear, .fog, "Dry, with fog from about 9:30 am")] {
            let outline = Outline(forecast: .made(Array(repeating: before, count: change) + [after], from: start), wording: Wording(zone: .gmt, locale: american))
            func sentence(at clock: String) throws -> String { outline.sentence(at: try instant(clock)).replacingOccurrences(of: "\u{A0}", with: " ") }
            // What is shown decides, not what time it really is: dragging past midnight takes the word away.
            for clock in ["2026-06-10T21:00:00Z", "2026-06-10T23:45:00Z"] {
                let sentence = try sentence(at: clock)
                #expect(sentence.hasPrefix(said + " tomorrow"), "\(sentence)")
            }
            for clock in ["2026-06-11T00:00:00Z", "2026-06-11T06:30:00Z"] {
                let sentence = try sentence(at: clock)
                #expect(sentence.hasPrefix(said) && !sentence.contains("tomorrow"), "\(sentence)")
            }
        }
    }

    @Test func tomorrowIsSaidOnceAndMidnightNeedsNone() throws {
        let some = Matter.some, rain = Matter.rain
        #expect(try sentence([some, some, some, some, rain, rain, some], at: "21:00") == "Rain from about 12:30 am tomorrow, easing by 3 am")
        #expect(try sentence([some, some, rain, rain, rain, rain, some], at: "20:00") == "Rain from about 9:30 pm, easing by 2 am tomorrow")
        #expect(try sentence([rain, rain, some, some, some, some, rain], at: "20:00") == "Rain until about 10 pm, and again from 1:30 am tomorrow")
        #expect(try sentence([rain, rain, rain, rain, rain, some, some, rain], at: "20:00") == "Rain until about 1 am tomorrow, and again from 2:30 am")
        #expect(try sentence([rain, rain, rain, rain, some], at: "20:00") == "Rain until about midnight")
        #expect(try sentence([some, some, some, some, rain, rain, some], at: "20:30") == "Rain from about midnight, easing by 2:30 am tomorrow")
    }

    /// Whose midnight it is matters: at the same instant it is evening in Lisbon and already morning in Tokyo.
    @Test func tomorrowIsCountedOnTheClockOfThePlace() throws {
        let evening = try instant("2026-06-10T20:00:00Z"), change = evening.addingTimeInterval(6 * 3600)
        func said(_ zone: String) throws -> String { Wording(zone: try #require(TimeZone(identifier: zone)), locale: american).hour(change, from: evening).replacingOccurrences(of: "\u{A0}", with: " ") }
        #expect(try said("Europe/Lisbon") == "3 am tomorrow")
        #expect(try said("Asia/Tokyo") == "11 am")
        #expect(try said("America/New_York") == "10 pm")
        // The clocks go back that night, so the day has 25 hours.
        let last = try instant("2026-10-24T22:30:00Z"), lisbon = Wording(zone: SamplePlaces.lisbon.timeZone, locale: american)
        #expect(lisbon.hour(last.addingTimeInterval(3600), from: last) == "12:30\u{A0}am tomorrow")
        #expect(lisbon.hour(last.addingTimeInterval(24 * 3600), from: last).hasSuffix("10:30\u{A0}pm tomorrow"))
        #expect(lisbon.hour(try instant("2026-06-11T23:00:00Z"), from: try instant("2026-06-10T22:50:00Z")) == "midnight tomorrow")
    }

    @Test func aForecastWithNothingLeftSaysSo() throws {
        let empty = Forecast(place: gmt, start: .now, hours: [], updated: .now)
        #expect(Outline(forecast: empty, wording: Wording(zone: .gmt)).sentence(at: .now) == "No forecast for this hour")
    }

    @Test func hoursAreSaidAsTheRegionSaysThem() throws {
        let four = try instant("2026-06-10T16:00:00Z")
        #expect(Wording(zone: .gmt, locale: american).hour(four) == "4\u{A0}pm")
        #expect(Wording(zone: .gmt, locale: Locale(identifier: "de_DE")).hour(four).hasPrefix("16"))
    }
}

struct ForecastTests {
    @Test func weatherMovesEvenlyBetweenHours() throws {
        let start = try instant("2026-06-10T09:00:00Z")
        let forecast = Forecast(place: gmt, start: start, hours: [.made(.clear, temperature: 10), .made(.clear, temperature: 14)], updated: start)
        #expect(forecast.at(start.addingTimeInterval(1800))?.temperature == 12)
        #expect(forecast.at(start.addingTimeInterval(-9999))?.temperature == 10)
        #expect(forecast.at(start.addingTimeInterval(99_999))?.temperature == 14)
    }

    @Test func windTurnsTheShortWayRound() {
        var a = Conditions.made(.clear), b = a
        (a.windFrom, b.windFrom) = (350, 20)
        #expect(abs(a.blended(with: b, 0.5).windFrom - 5) < 0.001)
    }

    /// Clocks go forward on 29 March 2026 in Lisbon and back on 25 October: those days have 23 and 25 hours.
    @Test(arguments: [("2026-03-29T10:00:00Z", 23.0), ("2026-10-25T10:00:00Z", 25), ("2026-06-10T10:00:00Z", 24)])
    func daysHaveTheHoursTheyReallyHave(_ now: String, _ hours: Double) throws {
        let now = try instant(now), start = SamplePlaces.lisbon.calendar.startOfDay(for: now)
        var wet = Conditions.made(.rain)
        wet.rain = 1
        let forecast = Forecast(place: SamplePlaces.lisbon, start: start, hours: Array(repeating: wet, count: 80), updated: now)
        let day = try #require(Almanac.days(forecast, from: now).first)
        #expect(day.rain == hours)
        #expect(day.date == start)
        #expect(day.matter == .rain)
    }

    @Test func aDayIsRememberedByItsRain() throws {
        let start = try instant("2026-06-10T00:00:00Z")
        let forecast = Forecast.made(Array(repeating: .some, count: 10) + [.rain, .rain] + Array(repeating: .some, count: 12), from: start)
        #expect(Almanac.days(forecast, from: start).map(\.matter) == [.rain, .some])
    }

    @Test func almanacCountsAHourAndADay() throws {
        let start = try instant("2026-06-10T00:00:00Z"), noon = start.addingTimeInterval(12 * 3600)
        let almanac = try #require(Almanac(.made([.clear], from: start), at: noon, now: noon))
        #expect(almanac.hours.count == 25)
        #expect(almanac.minutes.count == 60)
        #expect(almanac.burning?.contains(noon) == true)
        #expect(almanac.strongest.value > 6)
        #expect(Almanac(Forecast(place: gmt, start: start, hours: [], updated: start), at: noon, now: noon) == nil)
    }
}

struct UnitTests {
    @Test func temperatures() {
        #expect(TemperatureUnit.fahrenheit.degrees(100) == 212)
        #expect(TemperatureUnit.fahrenheit.degrees(-40) == -40)
        #expect(TemperatureUnit.celsius.degrees(-0.3) == 0)
        #expect(Remarks.degrees(-6) == "\u{2212}6°")
    }

    @Test func windPressureAndRain() {
        #expect(WindUnit.kilometresPerHour.value(10) == 36)
        #expect(abs(WindUnit.milesPerHour.value(10) - 22.369) < 0.001)
        #expect(abs(WindUnit.knots.value(10) - 19.438) < 0.001)
        #expect(abs(PressureUnit.inchesOfMercury.value(1013.25) - 29.92) < 0.005)
        #expect(RainUnit.inches.value(25.4) == 1)
    }

    @Test func eachRegionStartsWithItsOwnUnits() {
        let us = Units(locale: american), uk = Units(locale: british), france = Units(locale: Locale(identifier: "fr_FR"))
        #expect(us.temperature == .fahrenheit && us.wind == .milesPerHour && us.pressure == .inchesOfMercury && us.rain == .inches)
        #expect(uk.temperature == .celsius && uk.wind == .milesPerHour && uk.rain == .millimetres)
        #expect(france.temperature == .celsius && france.wind == .kilometresPerHour)
    }
}

struct RemarksTests {
    private let remarks = Remarks(units: Units(locale: Locale(identifier: "fr_FR")), wording: Wording(zone: .gmt, locale: american))

    private func almanac(_ matters: [Conditions.Matter], from start: String = "2026-06-10T00:00:00Z", after hours: Double = 9, length: Int = 240) throws -> Almanac {
        let start = try instant(start), at = start.addingTimeInterval(hours * 3600)
        return try #require(Almanac(.made(matters, from: start, length: length), at: at, now: at))
    }

    @Test func theNextHour() throws {
        #expect(remarks.minutes(try almanac([.clear])) == "No rain in the next hour")
        #expect(remarks.minutes(try almanac([.rain])) == "Steady rain for the next hour")
        #expect(remarks.minutes(try almanac([.snow])) == "Steady snow for the next hour")
        #expect(remarks.minutes(try almanac(Array(repeating: .cloud, count: 10) + [.rain])).hasPrefix("Rain starts in about "))
        #expect(remarks.minutes(try almanac(Array(repeating: .rain, count: 10) + [.cloud])).hasPrefix("Rain stops in about "))
    }

    @Test func theNextDaySaysWhichDayItsWarmestAndColdestHoursAreOn() throws {
        var a = try almanac([.clear], after: 20)
        func peak(_ step: Int, by change: Double) -> String {
            for i in a.hours.indices { a.hours[i].temperature = i == step ? 15 + change : 15 }
            return remarks.hours(a).replacingOccurrences(of: "\u{A0}", with: " ")
        }
        #expect(peak(2, by: 9) == "Up to 24° at about 10 pm")
        #expect(peak(4, by: 9) == "Up to 24° at about midnight")
        #expect(peak(19, by: 9) == "Up to 24° at about 3 pm tomorrow")
        #expect(peak(9, by: -9) == "Down to 6° by about 5 am tomorrow")
        a.date = a.date.addingTimeInterval(5 * 3600)
        #expect(peak(9, by: -9) == "Down to 6° by about 5 am", "after midnight the same hour is today")
    }

    @Test func theNextTenDays() throws {
        #expect(remarks.days(try almanac([.clear])).hasPrefix("Dry for the next 10 days"))
        #expect(remarks.days(try almanac([.rain])) == "Wet every day for the next 10 days")
        #expect(remarks.days(try almanac(Array(repeating: .some, count: 72) + [.rain])).hasPrefix("Dry until Saturday, and 7 wet days"))
    }

    @Test func sunAndMoon() throws {
        #expect(remarks.sun(try almanac([.clear], after: 1)).hasPrefix("Sunrise at 3:4"))
        #expect(remarks.sun(try almanac([.clear], after: 12)).hasPrefix("Sunset at 8:1"))
        #expect(remarks.sun(try almanac([.clear], after: 23)).hasPrefix("The sun set at 8:1"))
        #expect(Remarks.moon(0) == "New moon")
        #expect(Remarks.moon(0.5) == "Full moon")
        #expect(Remarks.moon(0.1).hasPrefix("A young moon"))
        #expect(Remarks.moon(0.9).hasPrefix("An old moon"))
    }

    @Test func windIsNamedByWhereItComesFrom() {
        #expect(Remarks.compass(0) == "north" && Remarks.compass(359) == "north" && Remarks.compass(226) == "south-west")
        #expect(Remarks.beaufort(0.2) == "Calm" && Remarks.beaufort(15) == "A gale")
    }

    @Test func chanceIsNeverCertain() { #expect(Remarks.chance(0.99) == "95%" && Remarks.chance(0.12) == "10%") }

    @Test func pressureSaysWhatItMeans() throws {
        var a = try almanac([.clear])
        a.pressureChange = 3
        #expect(remarks.pressure(a).contains("settle"))
        a.pressureChange = -3
        #expect(remarks.pressure(a).contains("change"))
    }

    @Test func lengthsAndAges() {
        #expect(Wording.length(8 * 3600 + 14 * 60) == "8 hours 14 minutes")
        #expect(Wording.length(3600) == "1 hour")
        #expect(Wording.age(20 * 60) == "20 minutes old")
        #expect(Wording.age(26 * 3600) == "26 hours old")
    }
}
