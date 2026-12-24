import Foundation

/// The journal a first launch opens on: ten weeks of one person's small pages, dated back from today.
enum SeedJournal {
    private struct Page {
        var daysAgo: Int
        var hour: Int
        var minute: Int
        var mood: Mood
        var tags: [String]
        var text: String
        var zone: String?

        init(_ daysAgo: Int, _ hour: Int, _ minute: Int, _ mood: Mood, _ tags: [String], _ text: String, zone: String? = nil) {
            self.daysAgo = daysAgo
            self.hour = hour
            self.minute = minute
            self.mood = mood
            self.tags = tags
            self.text = text
            self.zone = zone
        }
    }

    static func entries(clock: JournalClock) -> [Entry] {
        let today = clock.today
        let here = clock.timeZone()
        var pages = SeedPages.recent.map { page in
            Page(page.0, page.1, page.2, page.3, page.4, page.5, zone: page.6)
        }
        // An older page for today to echo: today's date last month, and a year ago.
        let lastMonth = today.yearMonth.adding(months: -1)
        let lastYear = today.yearMonth.adding(months: -12)
        let sameDayLastYear = LocalDay(year: lastYear.year, month: lastYear.month, day: min(today.day, lastYear.length))
        let sameDayLastMonth = LocalDay(year: lastMonth.year, month: lastMonth.month, day: min(today.day, lastMonth.length))
        pages.append(Page(
            today.ordinal - sameDayLastYear.ordinal, 21, 48, .clear, ["reading", "home"],
            "Started this instead of going to bed. If I’m still writing in a year, I’ll know what a year looks like."
        ))
        pages.append(Page(
            today.ordinal - sameDayLastMonth.ordinal, 17, 5, .calm, ["walking"],
            "The river had that flat pewter look. Stood on the footbridge until my hands got cold, thought about nothing, came home."
        ))
        return pages.enumerated().compactMap { index, page in
            entry(page, index: index, today: today, here: here, now: clock.now())
        }
    }

    private static func entry(_ page: Page, index: Int, today: LocalDay, here: TimeZone, now: Date) -> Entry? {
        let zone = page.zone.flatMap(TimeZone.init(identifier:)) ?? here
        let day = today.adding(days: -page.daysAgo)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = DateComponents(year: day.year, month: day.month, day: day.day, hour: page.hour, minute: page.minute)
        guard let date = calendar.date(from: parts), date < now else { return nil }
        return Entry(id: id(index), text: page.text, mood: page.mood, tags: page.tags, createdAt: date, timeZone: zone)
    }

    /// Fixed ids, so the sample pages are the same on every install and in every screenshot.
    private static func id(_ index: Int) -> UUID {
        let low = UInt8(index & 0xFF), mixed = UInt8((index &* 37) & 0xFF)
        return UUID(uuid: (0xB1, 0x07, mixed, low, 0x1A, 0x7E, 0x40, 0, 0x80, 0, 0xD0, 0x57, 0, 0, mixed, low))
    }
}
