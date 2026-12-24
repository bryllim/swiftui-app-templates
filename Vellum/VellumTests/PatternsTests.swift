import Foundation
import Testing
@testable import Vellum

@Suite("Months, and moods and tags together")
struct PatternsTests {
    private let march = YearMonth(year: 2026, month: 3)

    @Test("Entries land on their own days and other months stay out")
    func month() {
        let month = JournalMonth(month: march, entries: [
            entry(at: "2026-03-01T00:10:00Z"), entry(at: "2026-03-31T23:50:00Z"),
            entry(at: "2026-04-01T00:00:00Z"), entry(at: "2026-02-28T23:59:00Z")
        ])
        #expect(month.days.count == 31)
        #expect(month.pageCount == 2)
        #expect(month.days.filter { !$0.entries.isEmpty }.count == 2)
        #expect(month.days.first?.entries.count == 1 && month.days.last?.entries.count == 1)
    }

    @Test("A day is lit in its commonest mood")
    func dayMood() {
        let morning = entry("1", .calm, at: "2026-03-05T08:00:00Z")
        let noonPage = entry("2", .restless, at: "2026-03-05T12:00:00Z")
        let evening = entry("3", .calm, at: "2026-03-05T19:00:00Z")
        let night = entry("4", .low, at: "2026-03-05T23:00:00Z")
        let month = JournalMonth(month: march, entries: [night, evening, noonPage, morning])
        #expect(month.days[4].mood == .calm)
        // With every mood tied, the day ends as it ended.
        #expect(JournalMonth(month: march, entries: [morning, noonPage]).days[4].mood == .restless)
    }

    @Test("Every month up to this one is there, written in or not")
    func everyMonth() {
        let all = JournalMonth.all([entry(at: "2026-01-05T08:00:00Z")], upTo: march)
        #expect(all.map(\.month.month) == [3, 2, 1])
        #expect(all.map(\.pageCount) == [0, 0, 1])
        #expect(all.first?.summary == "Nothing written" && all.last?.summary == "1 page, mostly calm")
    }

    @Test("Counts and lift are right")
    func company() throws {
        let entries = [
            entry(.calm, ["walk"]), entry(.calm, ["walk"]), entry(.calm, []), entry(.restless, ["work"]),
            entry(.restless, ["work", "walk"]), entry(.low, [])
        ]
        let company = Company(entries: entries)
        let pair = try #require(company.pairs.first { $0.mood == .calm && $0.tag == "walk" })
        #expect(pair.count == 2)
        // 3 calm × 3 walk / 6 pages = 1.5 expected by chance.
        #expect(abs(pair.lift - 2 / 1.5) < 0.0001)
        #expect(company.closest?.tag == "work" && company.closest?.mood == .restless)
        #expect(company.pairs(for: "walk").map(\.mood) == [.calm, .restless])
    }

    @Test("One coincidence isn't a habit")
    func singleMeeting() {
        #expect(Company(entries: [entry(.low, ["rain"]), entry(.calm, [])]).closest == nil)
        #expect(Company(entries: []).pairs.isEmpty)
    }

    @Test("A thread is lit on its own days, a little on the days beside them, and nowhere else")
    func weave() {
        let month = JournalMonth(month: march, entries: [
            VellumTests.entry("a", .calm, tags: ["home"], at: "2026-03-10T08:00:00Z"), VellumTests.entry("b", .low, at: "2026-03-20T08:00:00Z")
        ])
        let calm = Weave(month).threads[Mood.calm.index]
        #expect(calm.days.count == 31 && calm.light(at: 9) == 1)
        #expect(calm.light(at: 8) > 0.3 && calm.light(at: 8) < 0.9 && calm.light(at: 8) == calm.light(at: 10))
        #expect(calm.light(at: 19) < 0.001)
        let home = Weave(month, tag: "home")
        #expect(home.threads[Mood.calm.index].light(at: 9) == 1)
        #expect(home.threads[Mood.low.index].days.allSatisfy { $0 == 0 })
    }

    @Test("The waiting band winds where the real one will, and favours no mood")
    func waitingBand() {
        let real = Loom(weave: Weave(JournalMonth(month: march, entries: [])), size: CGSize(width: 400, height: 268), margin: 28)
        let waiting = Loom(weave: Weave(restingFor: march.length), size: real.size, margin: 28)
        #expect(waiting.weave.dayCount == real.weave.dayCount && waiting.x(of: 30) == real.x(of: 30))
        for thread in Mood.allCases.indices {
            for day in [0.0, 11, 30] {
                #expect(waiting.place(thread, day: day).y == real.place(thread, day: day).y)
                #expect(waiting.weave.threads[thread].light(at: day) < 0.45)
            }
        }
    }

    private func entry(_ mood: Mood, _ tags: [String]) -> Entry { VellumTests.entry("x", mood, tags: tags) }
    private func entry(_ text: String = "x", _ mood: Mood = .calm, at iso: String) -> Entry { VellumTests.entry(text, mood, at: iso) }
}
