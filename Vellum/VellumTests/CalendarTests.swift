import Foundation
import Testing
@testable import Vellum

@Suite("Days and months")
struct CalendarTests {
    @Test("Ordinals agree with Foundation across sixty years, leap days included")
    func ordinals() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        for ordinal in stride(from: 0, through: 22_000, by: 1) {
            let date = Date(timeIntervalSince1970: Double(ordinal) * 86_400 + 43_200)
            let day = LocalDay(ordinal: ordinal)
            let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
            guard day == LocalDay(year: parts.year!, month: parts.month!, day: parts.day!),
                  day.ordinal == ordinal, day.weekday == parts.weekday else {
                Issue.record("Disagreed at \(ordinal)")
                return
            }
        }
    }

    @Test("The day is the writer's, not the reader's")
    func capturedDay() {
        // 23:30 on the 3rd in Lisbon is already the 4th in Manila.
        let written = entry(at: "2026-01-03T23:30:00Z", zone: lisbon)
        #expect(written.day == LocalDay(year: 2026, month: 1, day: 3))
        #expect(LocalDay(written.createdAt, in: manila) == LocalDay(year: 2026, month: 1, day: 4))
    }

    @Test("The stored day survives encoding and is never recomputed")
    func dayRoundTrip() throws {
        let written = entry(at: "2026-01-03T23:30:00Z", zone: lisbon)
        let data = try JSONEncoder().encode(written)
        #expect(try JSONDecoder().decode(Entry.self, from: data) == written)
        #expect(String(decoding: data, as: UTF8.self).contains("2026-01-03"))
    }

    @Test("Nonsense days are refused", arguments: ["\"2026-13-01\"", "\"yesterday\"", "\"2026-01\""])
    func badDays(json: String) {
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(LocalDay.self, from: Data(json.utf8)) }
    }

    @Test("Both sides of a clock change belong to the right day")
    func daylightSaving() {
        // New York springs forward at 02:00 on 8 March 2026, making that day 23 hours long.
        #expect(LocalDay(moment("2026-03-08T04:59:00Z"), in: newYork).day == 7)
        #expect(LocalDay(moment("2026-03-08T05:01:00Z"), in: newYork).day == 8)
        #expect(LocalDay(moment("2026-03-09T03:59:00Z"), in: newYork).day == 8)
        #expect(LocalDay(moment("2026-03-09T04:01:00Z"), in: newYork).day == 9)
        #expect(LocalDay(year: 2026, month: 3, day: 7).adding(days: 2) == LocalDay(year: 2026, month: 3, day: 9))
    }

    @Test("Month arithmetic wraps years in both directions")
    func months() {
        let january = YearMonth(year: 2026, month: 1)
        #expect(january.adding(months: -1) == YearMonth(year: 2025, month: 12))
        #expect(january.adding(months: 12) == YearMonth(year: 2027, month: 1))
        #expect(january.adding(months: -13) == YearMonth(year: 2024, month: 12))
        #expect(YearMonth(year: 2024, month: 2).length == 29)
        #expect(YearMonth(year: 2026, month: 2).length == 28)
        #expect(YearMonth(year: 2026, month: 12).length == 31)
    }

    @Test("Leading blanks follow the locale's first weekday")
    func leadingBlanks() {
        // 1 March 2026 is a Sunday.
        let march = YearMonth(year: 2026, month: 3)
        #expect(march.leadingBlanks(firstWeekday: 1) == 0)
        #expect(march.leadingBlanks(firstWeekday: 2) == 6)
    }
}

@Suite("This day before")
struct EchoTests {
    private let today = LocalDay(year: 2026, month: 3, day: 10)

    @Test("The nearest earlier year wins over a nearer month")
    func yearFirst() {
        let entries = [
            entry("last month", at: "2026-02-10T09:00:00Z"),
            entry("last year", at: "2025-03-10T09:00:00Z"),
            entry("long ago", at: "2023-03-10T09:00:00Z")
        ]
        let echo = Echo.find(on: today, in: entries)
        #expect(echo?.entry.text == "last year")
        #expect(echo?.ago == "a year ago")
    }

    @Test("Falls back to the same day of the nearest earlier month")
    func monthFallback() {
        let entries = [entry("december", at: "2025-12-10T09:00:00Z"), entry("january", at: "2026-01-10T09:00:00Z")]
        let echo = Echo.find(on: today, in: entries)
        #expect(echo?.entry.text == "january")
        #expect(echo?.ago == "2 months ago")
    }

    @Test("Today and other days are not echoes")
    func nothing() {
        #expect(Echo.find(on: today, in: [entry(at: "2026-03-10T09:00:00Z"), entry(at: "2026-02-11T09:00:00Z")]) == nil)
    }

    @Test("A leap day comes back on the 28th, once, and not when the 29th exists")
    func leapDay() {
        let leap = [entry("leap", at: "2024-02-29T09:00:00Z")]
        #expect(Echo.find(on: LocalDay(year: 2026, month: 2, day: 28), in: leap)?.distance == .years(2))
        #expect(Echo.find(on: LocalDay(year: 2028, month: 2, day: 28), in: leap) == nil)
        #expect(Echo.find(on: LocalDay(year: 2028, month: 2, day: 29), in: leap)?.distance == .years(4))
    }
}
