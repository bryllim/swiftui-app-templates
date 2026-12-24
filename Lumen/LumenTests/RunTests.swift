import Foundation
import Testing
@testable import Lumen

/// Thursday 12 March 2026 is "today" throughout.
private let today = Day(2026, 3, 12)

private func habit(_ schedule: Schedule, since daysAgo: Int, lit: [Int] = []) -> Habit {
    var habit = Habit(name: "Test", part: .evening, schedule: schedule, startedOn: today - daysAgo)
    for day in lit { habit.light(on: today - day, at: .distantPast) }
    return habit
}

private func runs(_ habit: Habit, on day: Day = today, week: Weekday = .monday) -> (current: Run, best: Run) {
    HabitHistory(habit, today: day, firstWeekday: week).runs
}

struct DailyRunTests {
    @Test func anUnlitTodayDoesNotEndTheRun() {
        #expect(runs(habit(.daily, since: 10, lit: [1, 2, 3])).current == .days(3))
        #expect(runs(habit(.daily, since: 10, lit: [0, 1, 2, 3])).current == .days(4))
    }

    @Test func aMissedDayEndsIt() {
        #expect(runs(habit(.daily, since: 10, lit: [0, 1, 3, 4, 5])).current == .days(2))
        #expect(runs(habit(.daily, since: 10, lit: [2, 3, 4])).current == .days(0))
    }

    @Test func bestRunIsRemembered() {
        #expect(runs(habit(.daily, since: 20, lit: [0, 5, 6, 7, 8, 12, 13])).best == .days(4))
    }

    @Test func aNewHabitHasNoRun() {
        #expect(runs(habit(.daily, since: 0)) == (.days(0), .days(0)))
        #expect(runs(habit(.daily, since: 0, lit: [0])) == (.days(1), .days(1)))
    }

    @Test func runsCrossMonthsYearsAndClockChanges() {
        var long = Habit(name: "Long", part: .evening, schedule: .daily, startedOn: Day(2025, 10, 1))
        for offset in 0...(today - Day(2025, 10, 1)) { long.light(on: Day(2025, 10, 1) + offset, at: .distantPast) }
        #expect(runs(long).current == .days(163))
    }

    @Test func fillingInAForgottenDayRejoinsTheRun() {
        var broken = habit(.daily, since: 10, lit: [0, 1, 3, 4])
        #expect(runs(broken).current == .days(2))
        broken.light(on: today - 2, at: .now)
        #expect(runs(broken).current == .days(5))
        broken.putOut(on: today - 1)
        #expect(runs(broken).current == .days(1))
    }
}

struct ChosenDayRunTests {
    // Mondays, Wednesdays and Fridays: 11, 9, 6, 4, 2 March are 1, 3, 6, 8, 10 days ago.
    private let days = Schedule.weekdays([.monday, .wednesday, .friday])

    @Test func daysNotAskedForNeverBreakARun() {
        #expect(runs(habit(days, since: 12, lit: [1, 3, 6, 8, 10])).current == .days(5))
    }

    @Test func missingAnAskedDayDoes() {
        #expect(runs(habit(days, since: 12, lit: [1, 6, 8, 10])).current == .days(1))
        #expect(runs(habit(days, since: 12, lit: [1, 6, 8, 10])).best == .days(3))
    }

    @Test func extraDaysAddToTheTotalButNotTheRun() {
        let keen = habit(days, since: 12, lit: [0, 1, 2, 3])
        #expect(runs(keen).current == .days(2))
        #expect(HabitHistory(keen, today: today, firstWeekday: .monday).totalLit == 4)
    }

    @Test func allSevenDaysIsDaily() {
        #expect(Schedule.weekdays(Set(Weekday.allCases)).normalised == .daily)
        #expect(Schedule.weekdays([]).isValid == false)
    }
}

struct PauseTests {
    @Test func pausedDaysAreSkipped() {
        var rested = habit(.daily, since: 20, lit: [0, 1, 8, 9, 10])
        rested.pause(from: today - 7)
        rested.resume(on: today - 1)
        #expect(runs(rested).current == .days(5))
    }

    @Test func aRunWaitsWhilePaused() {
        var resting = habit(.daily, since: 20, lit: [5, 6, 7])
        resting.pause(from: today - 4)
        #expect(runs(resting).current == .days(3))
        #expect(HabitHistory(resting, today: today, firstWeekday: .monday).mark(on: today) == .paused)
    }

    @Test func resumingMakesTodayCountAgain() {
        var habit = habit(.daily, since: 20, lit: [2, 3])
        habit.pause(from: today - 1)
        habit.resume(on: today)
        #expect(HabitHistory(habit, today: today, firstWeekday: .monday).mark(on: today) == .open)
        // Not lit today, and tomorrow comes.
        #expect(runs(habit, on: today + 1).current == .days(0))
    }

    @Test func pausingAndResumingTheSameDayLeavesNoTrace() {
        var habit = habit(.daily, since: 5)
        habit.pause(from: today)
        habit.resume(on: today)
        #expect(habit.pauses.isEmpty)
    }

    @Test func pausingTwiceIsOnePause() {
        var habit = habit(.daily, since: 5)
        habit.pause(from: today - 2)
        habit.pause(from: today)
        #expect(habit.pauses == [Pause(from: today - 2, until: nil)])
    }

    @Test func aHabitLitDuringAPauseStillCounts() {
        var keen = habit(.daily, since: 20, lit: [2, 3, 4])
        keen.pause(from: today - 3)
        #expect(runs(keen).current == .days(3))
    }
}

/// Weeks begin on Monday 9 March; last week was 2 to 8 March (4 to 10 days ago).
struct WeeklyRunTests {
    @Test func countsWeeksThatMetTheTarget() {
        let steady = habit(.timesPerWeek(2), since: 24, lit: [5, 7, 12, 14, 18, 20])
        #expect(runs(steady).current == .weeks(3))
    }

    @Test func thisWeekCannotEndARunButCanExtendIt() {
        #expect(runs(habit(.timesPerWeek(3), since: 17, lit: [0, 5, 6, 7])).current == .weeks(1))
        #expect(runs(habit(.timesPerWeek(3), since: 17, lit: [0, 1, 2, 5, 6, 7])).current == .weeks(2))
    }

    @Test func aShortWeekEndsIt() {
        let lapsed = habit(.timesPerWeek(2), since: 24, lit: [0, 1, 5, 12, 14, 18, 20])
        #expect(runs(lapsed) == (.weeks(1), .weeks(2)))
    }

    @Test func extraDaysDoNotCarryOver() {
        #expect(runs(habit(.timesPerWeek(2), since: 17, lit: [5, 12, 13, 14, 15, 16])).current == .weeks(0))
    }

    @Test func aFirstWeekCutShortIsForgiven() {
        // Began on Saturday 28 February with one day left after it.
        let began = habit(.timesPerWeek(3), since: 12, lit: [12, 5, 6, 7])
        #expect(runs(began).current == .weeks(1))
    }

    @Test func aPausedWeekIsSkippedNotBroken() {
        var rested = habit(.timesPerWeek(2), since: 24, lit: [12, 14, 18, 20])
        rested.pause(from: today - 9)
        rested.resume(on: today - 5)
        #expect(runs(rested).current == .weeks(2))
    }

    @Test func theFirstDayOfTheWeekDecidesWhichWeekADayIsIn() {
        // Sunday 8 March and Tuesday 10 March.
        let split = habit(.timesPerWeek(2), since: 30, lit: [4, 2])
        let monday = HabitHistory(split, today: today, firstWeekday: .monday).weekProgress(containing: today)
        let sunday = HabitHistory(split, today: today, firstWeekday: .sunday).weekProgress(containing: today)
        #expect(monday == WeekProgress(done: 1, target: 2))
        #expect(sunday == WeekProgress(done: 2, target: 2))
    }
}

struct RescheduleTests {
    @Test func changingTheDaysDoesNotRewriteThePast() {
        // Every day until a week ago, then Mondays only.
        var eased = habit(.daily, since: 14, lit: [14, 13, 12, 11, 10, 9, 8, 3])
        eased.reschedule(to: .weekdays([.monday]), from: today - 7)
        #expect(runs(eased).current == .days(8))
        let history = HabitHistory(eased, today: today, firstWeekday: .monday)
        #expect(history.mark(on: today - 5) == .rest)
        #expect(history.mark(on: today - 14) == .lit)
    }

    @Test func tighteningDoesNotPunishThePast() {
        var tighter = habit(.weekdays([.monday]), since: 14, lit: [10, 3])
        tighter.reschedule(to: .daily, from: today)
        #expect(runs(tighter).current == .days(2))
    }

    @Test func movingBetweenDaysAndWeeksStartsANewCount() {
        var changed = habit(.daily, since: 14, lit: Array(4...14))
        changed.reschedule(to: .timesPerWeek(2), from: today - 3)
        #expect(runs(changed) == (.weeks(0), .weeks(0)))
        changed.light(on: today - 1, at: .now)
        changed.light(on: today, at: .now)
        #expect(runs(changed).current == .weeks(1))
    }

    @Test func aChangeOfTargetAppliesFromTheWeekItWasMade() {
        var raised = habit(.timesPerWeek(1), since: 24, lit: [5, 12, 19])
        raised.reschedule(to: .timesPerWeek(3), from: today)
        #expect(runs(raised).current == .weeks(3))
        #expect(runs(raised, on: today + 7).current == .weeks(0))
    }

    @Test func aSecondChangeOnTheSameDayReplacesTheFirst() {
        var fickle = habit(.daily, since: 5)
        fickle.reschedule(to: .timesPerWeek(3), from: today)
        fickle.reschedule(to: .weekdays([.friday]), from: today)
        #expect(fickle.revisions.count == 2)
        fickle.reschedule(to: .daily, from: today)
        #expect(fickle.revisions.count == 1)
    }

    @Test func reschedulingOnTheFirstDayKeepsTheStart() {
        var fresh = habit(.daily, since: 0)
        fresh.reschedule(to: .timesPerWeek(2), from: today)
        #expect(fresh.revisions == [ScheduleRevision(from: today, schedule: .timesPerWeek(2))])
    }
}

struct TravelTests {
    @Test func flyingWestDoesNotShrinkTheRun() {
        // Lit on the 12th in Manila, then landed in Los Angeles where it is still the 11th.
        let traveller = habit(.daily, since: 10, lit: [0, 1, 2])
        #expect(runs(traveller, on: today - 1).current == .days(3))
    }

    @Test func flyingEastOverMidnightLeavesTheDayThatWasSkipped() {
        // The 13th never had an evening. It was asked for, so it is dark and can be filled in.
        let traveller = habit(.daily, since: 10, lit: [0, 1, 2])
        #expect(runs(traveller, on: today + 1).current == .days(3))
        #expect(runs(traveller, on: today + 2).current == .days(0))
    }

    @Test func lightingBeforeTheStartMovesTheStart() {
        var newborn = habit(.daily, since: 0)
        newborn.light(on: today - 1, at: .now)
        #expect(newborn.startedOn == today - 1)
        #expect(newborn.revisions.first?.from == today - 1)
        #expect(runs(newborn, on: today - 1).current == .days(1))
    }

    @Test func aWildClockCannotStretchTheRecordForever() {
        let odd = habit(.daily, since: 3, lit: [-4_000, 1, 2])
        #expect(runs(odd).current == .days(2))
        #expect(HabitHistory(odd, today: today, firstWeekday: .monday).mark(on: today + 1) == .outside)
    }
}

struct DaySummaryTests {
    @Test func onlyHabitsThatWereAskedForCount() {
        let histories = [habit(.daily, since: 5, lit: [1]), habit(.weekdays([.monday]), since: 5),
                         habit(.timesPerWeek(2), since: 5), habit(.daily, since: 0)]
            .map { HabitHistory($0, today: today, firstWeekday: .monday) }
        let yesterday = DaySummary(day: today - 1, histories: histories)
        #expect(yesterday.lit == 1 && yesterday.due == 1 && yesterday.brightness == 1)
        #expect(yesterday.isFull)
        #expect(DaySummary(day: today, histories: histories).due == 2)
        #expect(DaySummary(day: today - 30, histories: histories).isFull == false)
    }

    @Test func aHalfFinishedGoalIsHalfALight() {
        var water = Habit(name: "Water", part: .morning, goal: Goal(amount: 8, unit: "glasses"), schedule: .daily, startedOn: today - 3)
        water.setAmount(4, on: today - 1, at: .now)
        let read = habit(.daily, since: 3, lit: [1])
        let day = DaySummary(day: today - 1, histories: [water, read].map { HabitHistory($0, today: today, firstWeekday: .monday) })
        #expect(day.brightness == 0.75)
        #expect(day.lit == 1 && !day.isFull)
        #expect(abs(day.warmth - 2.0 / 3) < 0.001, "mostly evening light")
    }
}

struct TrendTests {
    private func history(_ habit: Habit) -> HabitHistory { HabitHistory(habit, today: today, firstWeekday: .monday) }

    @Test func aWeekIsAsBrightAsWhatItAskedFor() {
        // Thursday 12 March: this week began on the 9th.
        let monday = today - 3
        #expect(history(habit(.daily, since: 20, lit: [1, 2, 3])).brightness(ofWeekFrom: monday) == 1, "today is still open")
        #expect(history(habit(.daily, since: 20, lit: [2])).brightness(ofWeekFrom: monday) == 1.0 / 3)
        #expect(history(habit(.daily, since: 20)).brightness(ofWeekFrom: monday - 28) == nil)
        #expect(history(habit(.weekdays([.sunday]), since: 20)).brightness(ofWeekFrom: monday) == nil)
        #expect(history(habit(.timesPerWeek(4), since: 30, lit: [5, 6])).brightness(ofWeekFrom: monday - 7) == 0.5)
        #expect(history(habit(.timesPerWeek(4), since: 30, lit: [1, 2])).brightness(ofWeekFrom: monday) == 1, "only part of the week has passed")
        var paused = habit(.daily, since: 30)
        paused.pause(from: today - 20)
        #expect(history(paused).brightness(ofWeekFrom: monday) == nil)
    }

    @Test func theTrendIsOnePlainSentence() {
        #expect(Wording.trend(Tally(done: 26, asked: 28), before: Tally(done: 20, asked: 28))
                == "Done 26 of 28 times in the last four weeks, up from 20 of 28 in the four before.")
        #expect(Wording.trend(Tally(done: 28, asked: 28), before: nil) == "Done every time in the last four weeks.")
        #expect(Wording.trend(Tally(done: 28, asked: 28), before: Tally(done: 28, asked: 28)) == "Done every time in the last eight weeks.")
        #expect(Wording.trend(Tally(done: 9, asked: nil), before: Tally(done: 13, asked: nil))
                == "Done 9 times in the last four weeks, down from 13 in the four before.")
        #expect(Wording.trend(Tally(done: 0, asked: 28), before: nil) == "Not done in the last four weeks.")
        #expect(Wording.trend(Tally(done: 0, asked: 0), before: nil) == "Nothing was due in the last four weeks.")
    }

    @Test func theRecordCountsTheStreakAndTheTotal() {
        let start = Day(2025, 10, 22)
        #expect(Wording.record(current: .days(3), best: .days(9), total: 40, since: start).hasPrefix("3 days in a row, 9 at best. 40 days in all"))
        #expect(Wording.record(current: .weeks(1), best: .weeks(1), total: 2, since: start).hasPrefix("1 week in a row, the best yet."))
        #expect(Wording.record(current: .days(0), best: .days(0), total: 0, since: start) == "Nothing recorded yet.")
    }

    @Test func theCurveNeverSwingsPastItsPoints() {
        let layout = CurveLayout(width: 345, weeks: 12)
        let values: [Double?] = [nil, nil, 1, 1, 0.1, 1, 0.9, nil, 0.4, 1, 1, 0]
        let runs = layout.runs(values)
        #expect(runs.map(\.count) == [5, 4], "a missing week breaks the line")
        for run in runs {
            let bounds = CurveLine(points: run).path(in: .zero).boundingRect
            #expect(bounds.minY >= layout.y(ofBrightness: 1) - 0.01)
            #expect(bounds.maxY <= layout.y(ofBrightness: 0) + 0.01)
        }
        #expect(CurveLine(points: []).path(in: .zero).isEmpty)
        #expect(layout.week(at: -50) == 0 && layout.week(at: 900) == 11)
        #expect(layout.day(at: 20) == nil && layout.day(at: 9_000) == 6)
        let point = layout.center(ofDay: 4, inWeek: 7)
        #expect(layout.week(at: point.x) == 7 && layout.day(at: point.y) == 4)
    }
}
