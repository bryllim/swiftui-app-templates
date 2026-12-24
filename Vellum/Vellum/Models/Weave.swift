import Foundation

/// A month as six threads, one for each mood, and how brightly each is lit on every day.
struct Weave: Hashable, Sendable {
    struct Thread: Hashable, Sendable {
        let mood: Mood
        /// The share of each day's pages kept in this mood.
        let days: [Double]

        /// How brightly the thread is lit at any point along the month, 0 to 1. Light spreads into the days on
        /// either side, so a thread swells and thins instead of switching on and off, and two days running are
        /// one long swell.
        func light(at day: Double) -> Double {
            var sum = 0.0
            for (index, share) in days.enumerated() where share > 0 {
                let away = Double(index) - day
                sum += share * exp(-away * away / 3.4)
            }
            return min(1, sum)
        }
    }

    let threads: [Thread]
    let dayCount: Int

    /// - Parameter tag: Only pages with this tag light the threads. Nil for all of them.
    init(_ month: JournalMonth, tag: String? = nil) {
        let days = month.days.map { day in day.entries.filter { page in tag.map(page.tags.contains) ?? true } }
        dayCount = days.count
        threads = Mood.allCases.map { mood in
            Thread(mood: mood, days: days.map { pages in
                pages.isEmpty ? 0 : Double(pages.filter { $0.mood == mood }.count) / Double(pages.count)
            })
        }
    }

    /// Threads that say nothing yet: each a little open all the way along, in slow swells, and none more than another.
    init(restingFor dayCount: Int) {
        self.dayCount = dayCount
        threads = Mood.allCases.map { mood in
            Thread(mood: mood, days: (0..<dayCount).map { 0.07 + 0.045 * sin(Double($0) * 0.42 + Double(mood.index) * 1.7) })
        }
    }
}
