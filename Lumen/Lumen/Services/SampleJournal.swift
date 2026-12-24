import Foundation

/// The journal a first launch opens on: one person's year so far, with the
/// gaps, long names and changes of mind that real records have.
enum SampleJournal {
    /// How much of today is already done.
    enum Progress: Sendable { case none, some, all }

    /// Fixed, so previews and launch arguments can name a habit before it is loaded.
    static let habitIDs: [Int: Habit.ID] = Dictionary(uniqueKeysWithValues: (0..<8).compactMap { index in
        UUID(uuidString: "0A3B7C1E-0000-4000-8000-00000000000\(index)").map { (index, $0) }
    })

    static func make(today: Day, progress: Progress = .some, timeZone: TimeZone = .current) -> Journal {
        let span = Span(today: today)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var habits = recipes(span).enumerated().map { $1.build(index: $0, span: span, calendar: calendar) }

        let done: [Int] = switch progress {
        case .none: []
        case .some: [0]
        case .all: habits.indices.filter { !habits[$0].isPaused(on: today) }
        }
        for (step, index) in done.enumerated() {
            habits[index].light(on: today, at: moment(today, hour: 7, minute: 10 + step * 7, in: calendar))
        }
        if progress == .some {
            habits[1].setAmount(5, on: today, at: moment(today, hour: 15, minute: 0, in: calendar))
        }
        return Journal(habits: habits)
    }

    /// The stretch of time the samples cover, and the two weeks in it that went badly.
    private struct Span {
        var today: Day
        /// Early January, or five months back when the year is too young to have much to show.
        var start: Day

        init(today: Day) {
            self.today = today
            start = min(Day(today.year, 1, 4), today - 148)
        }

        /// The day this far through, from 0 to 1. Habits join at different points along it.
        func day(_ share: Double) -> Day { start + Int(Double(today - start) * share) }

        /// A week in bed, then a week and a half away.
        var illness: ClosedRange<Day> { day(0.27)...(day(0.27) + 7) }
        var holiday: ClosedRange<Day> { day(0.62)...(day(0.62) + 9) }
    }

    private struct Recipe {
        var name: String
        var part: DayPart
        var goal: Goal?
        var schedule: Schedule
        /// How far through the span this habit was taken up.
        var joined: Double
        /// Days ago, within the last six weeks, that were asked for but not done.
        var gaps: Set<Int> = []
        /// How often it was missed before that, from 0 to 1.
        var missed: Double
        var change: (inout Habit) -> Void = { _ in }
        var hour: Int

        func build(index: Int, span: Span, calendar: Calendar) -> Habit {
            let today = span.today
            var habit = Habit(id: SampleJournal.habitIDs[index, default: UUID()], name: name, part: part, goal: goal,
                              schedule: schedule, startedOn: span.day(joined))
            change(&habit)
            for daysAgo in stride(from: today - habit.startedOn, to: 0, by: -1) {
                let day = today - daysAgo
                guard !habit.isPaused(on: day), asksOrFits(habit, day) else { continue }
                // Spreads the times out so the history does not look machine-made.
                let moment = SampleJournal.moment(day, hour: hour, minute: (day.number * 17) % 55, in: calendar)
                if !isMissed(day, daysAgo, index, span) {
                    habit.light(on: day, at: moment)
                } else if let goal {
                    // A missed goal is rarely nothing at all.
                    habit.setAmount(goal.amount * (2 + day.number % 5) / 8, on: day, at: moment)
                }
            }
            return habit
        }

        /// Recent weeks are written out by hand. Further back a fixed scatter decides, so the
        /// same date always gives the same journal.
        private func isMissed(_ day: Day, _ daysAgo: Int, _ index: Int, _ span: Span) -> Bool {
            if daysAgo <= 42 { return gaps.contains(daysAgo) }
            let isThin = span.illness.contains(day) || span.holiday.contains(day)
            var mixed = UInt64(truncatingIfNeeded: day.number &* 31 &+ index) &* 0x9E37_79B9_7F4A_7C15
            mixed = (mixed ^ (mixed >> 29)) &* 0xBF58_476D_1CE4_E5B9
            return Double(mixed >> 40) / Double(1 << 24) < (isThin ? 0.72 : missed)
        }

        /// Weekly targets have no fixed days, so the sample person favours Tuesday,
        /// Thursday and Saturday.
        private func asksOrFits(_ habit: Habit, _ day: Day) -> Bool {
            if case .timesPerWeek(let times) = habit.schedule(on: day) {
                return [Weekday.tuesday, .thursday, .saturday, .sunday].prefix(times).contains(day.weekday)
            }
            return habit.schedule(on: day).asks(for: day)
        }
    }

    /// One calendar serves a whole year of these. Making one for each is most of the cost.
    private static func moment(_ day: Day, hour: Int, minute: Int, in calendar: Calendar) -> Date {
        let parts = DateComponents(year: day.year, month: day.month, day: day.dayOfMonth, hour: hour, minute: minute)
        return calendar.date(from: parts) ?? Date(timeIntervalSince1970: Double(day.number) * 86_400)
    }

    private static func note(_ text: String, _ day: Day) -> HabitNote {
        HabitNote(day: day, writtenAt: FixedTime(day, hour: 22, minute: 5).now, text: text)
    }

    /// In the order of a day, so the lights warm from left to right.
    private static func recipes(_ span: Span) -> [Recipe] {
        let today = span.today
        return [
            Recipe(name: "Stretch", part: .morning, schedule: .daily, joined: 0.45,
                   gaps: [13, 19, 33, 34, 35], missed: 0.1, hour: 7),
            Recipe(name: "Drink water", part: .midday, goal: Goal(amount: 8, unit: "glasses"), schedule: .daily,
                   joined: 0.7, gaps: [3, 8, 9, 15, 22, 28, 29, 30, 36], missed: 0.2, hour: 16),
            Recipe(name: "Run", part: .afternoon, schedule: .timesPerWeek(2), joined: 0.05, missed: 0.12, change: { habit in
                habit.reschedule(to: .timesPerWeek(3), from: today - 45)
                habit.addNote(note("Up to three a week now that the knee has settled.", today - 45))
            }, hour: 18),
            Recipe(name: "Water the balcony tomatoes", part: .afternoon,
                   schedule: .weekdays([.monday, .wednesday, .thursday, .sunday]), joined: 0.24,
                   gaps: [38, 39, 40, 41, 42], missed: 0.08, hour: 18),
            Recipe(name: "Read ten pages", part: .evening, schedule: .daily, joined: 0,
                   gaps: [24, 37, 38, 39], missed: 0.05, change: { habit in
                habit.addNote(note("In bed with flu since the weekend. Starting again.", span.illness.upperBound))
                habit.addNote(note("Finished The Summer Book. Starting the Ogawa next.", today - 31))
                habit.addNote(note("Two pages counts when the train is late.", today - 6))
            }, hour: 21),
            Recipe(name: "Write three lines", part: .evening, schedule: .daily, joined: 0.12,
                   gaps: [1, 11, 12], missed: 0.1, hour: 22),
            Recipe(name: "Call home", part: .evening, schedule: .weekdays([(today + 3).weekday]), joined: 0.02,
                   missed: 0.05, hour: 20),
            Recipe(name: "Practise cello", part: .afternoon, goal: Goal(amount: 20, unit: "minutes"), schedule: .daily,
                   joined: 0.36, gaps: [20, 31, 32], missed: 0.12, change: { habit in
                habit.pause(from: today - 16)
                habit.addNote(note("Shoulder. A month off, then ten minutes at a time.", today - 16))
            }, hour: 17),
        ]
    }
}
