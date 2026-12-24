import Foundation
import Testing
@testable import Lumen

@MainActor
struct HomeViewModelTests {
    @Test func lightsAndPutsOut() async throws {
        let habit = Stage.habit(lit: [1, 2])
        let model = HomeViewModel(repository: Stage.repository([habit]), time: Stage.time)
        await model.load()
        #expect(model.state.value?.habits.first?.caption == "2 days in a row")
        #expect(await model.light(habit.id))
        #expect(model.state.value?.habits.first?.isLit == true)
        #expect(model.state.value?.habits.first?.caption == "3 days in a row")
        #expect(model.state.value?.isEverythingLit == true)
        #expect(await model.putOut(habit.id))
        #expect(model.state.value?.habits.first?.caption == "2 days in a row")
    }

    @Test func aFailedSaveLeavesTheLightOffAndSaysSo() async {
        let habit = Stage.habit()
        let model = HomeViewModel(repository: Stage.repository([habit], .failingWrites), time: Stage.time)
        await model.load()
        #expect(await model.light(habit.id) == false)
        #expect(model.state.value?.habits.first?.isLit == false)
        #expect(model.notice != nil)
        model.dismissNotice()
        #expect(model.notice == nil)
    }

    @Test func theSmallHoursStillBelongToThursday() async throws {
        let late = FixedTime(Stage.today + 1, hour: 1, minute: 20, timeZone: Stage.zone)
        let habit = Stage.habit()
        let repository = Stage.repository([habit])
        let model = HomeViewModel(repository: repository, time: late)
        await model.load()
        #expect(model.state.value?.day == Stage.today)
        #expect(model.state.value?.title == Wording.weekday(Stage.today))
        #expect(model.state.value?.lateNote != nil)
        await model.light(habit.id)
        #expect(try await repository.journal().habits[0].isLit(on: Stage.today))
    }

    @Test func habitsNotAskedForAreRestingUntilLit() async {
        var paused = Stage.habit("Paused")
        paused.pause(from: Stage.today - 2)
        let friday = Stage.habit("Friday", .weekdays([.friday]))
        let monday = Stage.habit("Monday", .weekdays([.monday]))
        let met = Stage.habit("Met", .timesPerWeek(2), since: 5, lit: [1, 2])
        let unmet = Stage.habit("Unmet", .timesPerWeek(3), since: 5, lit: [1, 2])
        let model = HomeViewModel(repository: Stage.repository([paused, friday, monday, met, unmet]), time: Stage.time)
        await model.load()
        #expect(model.state.value?.habits.map(\.name) == ["Unmet"])
        #expect(model.state.value?.resting.map(\.name) == ["Paused", "Friday", "Monday", "Met"])
        #expect(model.state.value?.resting[1].rest == "Back tomorrow")
        #expect(model.state.value?.resting[2].rest == "Back on \(Wording.weekday(Day(2026, 3, 16)))")
        await model.light(met.id)
        #expect(model.state.value?.habits.map(\.name) == ["Met", "Unmet"])
    }

    @Test func aCountedHabitFillsAndEmpties() async throws {
        let habit = Stage.habit("Water", goal: Goal(amount: 8, unit: "glasses"))
        let model = HomeViewModel(repository: Stage.repository([habit]), time: Stage.time)
        await model.load()
        #expect(await model.setAmount(6, for: habit.id))
        #expect(model.state.value?.habits.first?.progress == 0.75)
        #expect(model.state.value?.habits.first?.caption == "6 of 8 glasses")
        #expect(model.state.value?.brightness == 0.75)
        #expect(model.state.value?.litCount == 0)
        #expect(await model.setAmount(8, for: habit.id))
        #expect(model.state.value?.isEverythingLit == true)
        #expect(await model.setAmount(7, for: habit.id))
        #expect(model.state.value?.habits.first?.isLit == false)
        #expect(await model.light(habit.id))
        #expect(model.state.value?.habits.first?.amount == 8)
    }

    @Test func theRoomBrightensAStepAtATime() async {
        let habits = (0..<4).map { Stage.habit("Habit \($0)") }
        let model = HomeViewModel(repository: Stage.repository(habits), time: Stage.time)
        await model.load()
        #expect(model.state.value?.brightness == 0)
        #expect(model.state.value?.firstUnlit == habits[0].id)
        await model.light(habits[0].id)
        #expect(model.state.value?.brightness == 0.25)
        #expect(model.state.value?.warmth == 1)
        #expect(model.state.value?.firstUnlit == habits[1].id)
        #expect(model.state.value?.summary == "1 of 4 done")
    }

    @Test func theWeekShowsWhatWasDone() async throws {
        let model = HomeViewModel(repository: Stage.repository([Stage.habit(since: 2, lit: [1])]), time: Stage.time)
        await model.load()
        let week = try #require(model.state.value?.habits.first?.week)
        #expect(week.map(\.day) == (0..<7).map { Day(2026, 3, 9) + $0 })
        #expect(week.map(\.level) == [0, 0, 1, 0, 0, 0, 0])
        #expect(week.map(\.isAsked) == [false, true, true, true, false, false, false])
    }

    @Test func followsChangesMadeElsewhere() async throws {
        let habit = Stage.habit()
        let repository = Stage.repository([habit])
        let model = HomeViewModel(repository: repository, time: Stage.time)
        let watching = Task { await model.observe() }
        #expect(await eventually { model.state.value?.habits.count == 1 })
        try await repository.add(Stage.habit("Another"))
        #expect(await eventually { model.state.value?.habits.count == 2 })
        watching.cancel()
    }
}

@MainActor
struct HabitDetailViewModelTests {
    private func model(_ habit: Habit, _ behaviour: MockHabitRepository.Behaviour = .normal) -> HabitDetailViewModel {
        HabitDetailViewModel(habitID: habit.id, repository: Stage.repository([habit], behaviour), time: Stage.time)
    }

    @Test func reportsRunsAndWeeks() async throws {
        let model = model(Stage.habit(since: 30, lit: [0, 1, 2, 10, 11, 12, 13]))
        await model.load()
        let content = try #require(model.state.value)
        #expect(content.current == .days(3))
        #expect(content.best == .days(4))
        #expect(content.weeks.count == HabitDetailContent.weekCount)
        #expect(content.weeks.last?.start == Day(2026, 3, 9))
        #expect(content.mark(on: Stage.today) == .lit)
        #expect(content.mark(on: Stage.today - 5) == .missed)
        #expect(content.mark(on: Stage.today - 31) == .outside)
        #expect(content.readings[Stage.today] == "Done at \(Wording.time(FixedTime(Stage.today, hour: 20, timeZone: Stage.zone).now, in: Stage.zone))")
    }

    @Test func fillsInAForgottenDay() async {
        let model = model(Stage.habit(since: 9, lit: [0, 1, 3, 4]))
        await model.load()
        model.select(Stage.today - 2)
        #expect(model.canToggleFocusedDay)
        await model.toggleFocusedDay()
        #expect(model.state.value?.current == .days(5))
        #expect(model.state.value?.readings[Stage.today - 2]?.contains("marked on") == true)
    }

    @Test func selectionStaysInsideTheHistory() async {
        let model = model(Stage.habit())
        await model.load()
        model.step(by: 1)
        #expect(model.focusedDay == Stage.today)
        model.select(Stage.today - 4_000)
        #expect(model.focusedDay == model.state.value?.weeks.first?.start)
        #expect(model.canToggleFocusedDay == false)
    }

    @Test func pausesAndResumes() async {
        let model = model(Stage.habit(lit: [1, 2, 3]))
        await model.load()
        await model.togglePause()
        #expect(model.state.value?.isPaused == true)
        #expect(model.state.value?.current == .days(3))
        await model.togglePause()
        #expect(model.state.value?.isPaused == false)
    }

    @Test func keepsNotesAndKeepsTheDraftWhenSavingFails() async {
        let model = model(Stage.habit())
        await model.load()
        model.noteDraft = "   "
        #expect(model.canAddNote == false)
        model.noteDraft = " Rained all evening. "
        await model.addNote()
        #expect(model.state.value?.notes.map(\.text) == ["Rained all evening."])
        #expect(model.noteDraft.isEmpty)
        if let note = model.state.value?.notes.first { await model.deleteNote(note.id) }
        #expect(model.state.value?.notes.isEmpty == true)

        let failing = self.model(Stage.habit(), .failingWrites)
        await failing.load()
        failing.noteDraft = "Keep me"
        await failing.addNote()
        #expect(failing.noteDraft == "Keep me")
        #expect(failing.notice != nil)
    }

    @Test func deletingLeavesTheScreenEmpty() async {
        let model = model(Stage.habit())
        await model.load()
        #expect(await model.delete())
        await model.load()
        #expect(model.state.isEmpty)
    }
}

@MainActor
struct HabitFormViewModelTests {
    @Test func createsAHabitForToday() async throws {
        let repository = Stage.repository([Stage.habit()])
        let model = HabitFormViewModel(mode: .create, repository: repository, time: Stage.time)
        await model.load()
        #expect(model.state.value?.part == .morning, "a time of day not used yet")
        #expect(await model.save() == false)
        #expect(model.problem == .name && model.createdID == nil)
        model.edit { $0.name = "  Floss  " }
        #expect(model.problem == nil)
        model.edit { ($0.rhythm, $0.weekdays) = (.chosen, []) }
        #expect(await model.save() == false && model.problem == .days && model.refusals == 2)
        model.edit { $0.weekdays = [.tuesday] }
        #expect(await model.save())
        let habit = try #require(await repository.journal().habits.last)
        #expect(habit.id == model.createdID && habit.name == "Floss")
        #expect(habit.schedule == .weekdays([.tuesday]))
        #expect(habit.startedOn == Stage.today)
    }

    @Test func aCountedHabitNeedsAnAmountAndAUnit() async throws {
        let repository = Stage.repository([])
        let model = HabitFormViewModel(mode: .create, repository: repository, time: Stage.time)
        await model.load()
        model.edit { ($0.name, $0.isCounted, $0.amount) = ("Drink water", true, 500) }
        #expect(model.state.value?.amount == Goal.range.upperBound)
        #expect(await model.save() == false && model.problem == .unit, "it doesn't say what is counted")
        model.edit { ($0.unit, $0.amount) = (" glasses ", 6) }
        #expect(model.problem == nil)
        #expect(await model.save())
        #expect(try await repository.journal().habits.last?.goal == Goal(amount: 6, unit: "glasses"))
    }

    @Test func loweringAGoalPastTodaysAmountLightsToday() async throws {
        var habit = Stage.habit("Water", goal: Goal(amount: 8, unit: "glasses"), lit: [1])
        habit.setAmount(5, on: Stage.today, at: Stage.time.now)
        let repository = Stage.repository([habit])
        let model = HabitFormViewModel(mode: .edit(habit.id), repository: repository, time: Stage.time)
        await model.load()
        #expect(model.state.value?.isCounted == true && model.state.value?.amount == 8 && model.hasChanges == false)
        model.edit { $0.amount = 5 }
        #expect(await model.save())
        let saved = try #require(await repository.journal().habit(habit.id))
        #expect(saved.isLit(on: Stage.today) && saved.isLit(on: Stage.today - 1))
        model.edit { $0.isCounted = false }
        #expect(await model.save())
        #expect(try await repository.journal().habit(habit.id)?.goal == nil)
    }

    @Test func editingKeepsTheHistory() async throws {
        let habit = Stage.habit(since: 9, lit: [1, 2, 3])
        let repository = Stage.repository([habit])
        let model = HabitFormViewModel(mode: .edit(habit.id), repository: repository, time: Stage.time)
        await model.load()
        #expect(model.hasChanges == false)
        model.edit { ($0.name, $0.rhythm, $0.timesPerWeek) = ("Read more", .weekly, 4) }
        #expect(model.hasChanges)
        #expect(await model.save())
        let saved = try #require(await repository.journal().habit(habit.id))
        #expect(saved.name == "Read more")
        #expect(saved.lightings.count == 3)
        #expect(saved.schedule(on: Stage.today - 1) == .daily)
        #expect(saved.schedule(on: Stage.today) == .timesPerWeek(4))
    }

    @Test func aFailedSaveKeepsTheDraft() async {
        let model = HabitFormViewModel(mode: .create, repository: Stage.repository([], .failingWrites), time: Stage.time)
        await model.load()
        model.edit { $0.name = "Walk" }
        #expect(await model.save() == false)
        #expect(model.state.value?.name == "Walk")
        #expect(model.problem == .storage && model.createdID == nil)
        #expect(model.isSaving == false)
    }

    @Test func longNamesAreTrimmedToFit() async {
        let model = HabitFormViewModel(mode: .create, repository: Stage.repository([]), time: Stage.time)
        await model.load()
        model.edit { $0.name = String(repeating: "a", count: 200) }
        #expect(model.state.value?.name.count == HabitFormViewModel.nameLimit)
    }

    @Test func aDeletedHabitCanBecomeANewOne() async {
        let model = HabitFormViewModel(mode: .edit(UUID()), repository: Stage.repository([]), time: Stage.time)
        await model.load()
        #expect(model.state.isEmpty)
        await model.startOver()
        #expect(model.state.value != nil)
        #expect(model.isEditing == false)
    }
}

@MainActor
struct YearViewModelTests {
    private func loaded(_ habits: [Habit]) async -> YearViewModel {
        let model = YearViewModel(repository: Stage.repository(habits), time: Stage.time)
        await model.load()
        return model
    }

    @Test func showsTheWholeYearAndCanLookBack() async {
        let model = await loaded([Stage.habit(since: 100, lit: [0, 1, 2, 80])])
        #expect(model.state.value?.days.count == 365)
        #expect(model.state.value?.summary == "3 full days so far")
        #expect(model.state.value?.hasEarlier == true && model.state.value?.hasLater == false)
        model.turn(by: -1)
        #expect(model.state.value?.year == 2025)
        #expect(model.state.value?.summary == "1 full day")
        model.turn(by: -1)
        #expect(model.state.value?.year == 2025, "nothing happened before the first habit")
        model.turn(by: 1)
        #expect(model.state.value?.year == 2026)
    }

    @Test func narrowsToOneHabit() async {
        let read = Stage.habit("Read", since: 9, lit: [1, 2])
        let model = await loaded([read, Stage.habit("Walk", since: 9, lit: [1])])
        #expect(model.state.value?.summary == "1 full day so far")
        model.show(read.id)
        #expect(model.state.value?.choice.name == "Read")
        #expect(model.state.value?.summary == "Done on 2 days so far")
        model.show(UUID())
        #expect(model.state.value?.choice == .all, "a deleted habit falls back to all of them")
    }

    @Test func readsADayAtATimeAndStopsAtToday() async {
        let read = Stage.habit("Read", since: 9, lit: [1, 2])
        let model = await loaded([read, Stage.habit("Walk", since: 9, lit: [1])])
        #expect(model.reading == nil)
        model.step(by: 0)
        #expect(model.selected == Stage.today && model.reading == "0 of 2 done")
        model.step(by: -1)
        #expect(model.reading == "All done")
        model.step(by: 60)
        #expect(model.selected == Stage.today)
        model.show(read.id)
        model.select(Stage.today - 3)
        #expect(model.reading == "Missed")
        model.select(nil)
        #expect(model.reading == nil)
    }

    @Test func everyDotCanBeFoundAgain() {
        let grid = YearGrid(size: CGSize(width: 353, height: 560), count: 365)
        #expect((0..<365).allSatisfy { grid.index(at: grid.center(of: $0)) == $0 })
        #expect(grid.index(at: CGPoint(x: -40, y: -40)) == 0)
        #expect(grid.index(at: CGPoint(x: 900, y: 900)) == 364)
    }
}

@MainActor
struct ArrangeDayAndSettingsTests {
    @Test func reordersAndSaves() async throws {
        let habits = ["A", "B", "C"].map { Stage.habit($0) }
        let repository = Stage.repository(habits)
        let model = ArrangeViewModel(repository: repository)
        await model.load()
        model.move(habits[2].id, to: 0)
        await model.commit()
        #expect(try await repository.journal().habits.map(\.name) == ["C", "A", "B"])
        await model.nudge(habits[2].id, by: 1)
        #expect(try await repository.journal().habits.map(\.name) == ["A", "C", "B"])
        await model.nudge(habits[1].id, by: 9)
        #expect(model.state.value?.map(\.name) == ["A", "C", "B"])
    }

    @Test func aFailedReorderGoesBack() async {
        let habits = ["A", "B"].map { Stage.habit($0) }
        let model = ArrangeViewModel(repository: Stage.repository(habits, .failingWrites))
        await model.load()
        await model.nudge(habits[0].id, by: 1)
        #expect(model.state.value?.map(\.name) == ["A", "B"])
        #expect(model.notice != nil)
    }

    @Test func aStaleOrderCannotDropAHabit() {
        let habits = ["A", "B", "C"].map { Stage.habit($0) }
        var journal = Journal(habits: habits)
        journal.reorder([habits[1].id, UUID()])
        #expect(journal.habits.map(\.name) == ["B", "A", "C"])
    }

    @Test func correctsAPastDay() async {
        let habit = Stage.habit(lit: [1])
        let model = DayViewModel(day: Stage.today - 2, repository: Stage.repository([habit]), time: Stage.time)
        await model.load()
        #expect(model.state.value?.habits.first?.mark == .missed)
        await model.toggle(habit.id)
        #expect(model.state.value?.habits.first?.isLit == true)
        #expect(model.state.value?.summary == "All done.")
    }

    @Test func changingTheRolloverDoesNotMoveRecordedDays() async throws {
        let habit = Stage.habit(lit: [0, 1])
        let repository = Stage.repository([habit])
        let model = SettingsViewModel(repository: repository, time: Stage.time)
        await model.load()
        await model.change { $0.rolloverHour = 5 }
        #expect(model.settings.rolloverHour == 5)
        #expect(try await repository.journal().habits[0].lightings.count == 2)
        #expect(await model.removeEverything())
        #expect(model.state.isEmpty)
        #expect(model.settings.rolloverHour == 5)
        await model.addSamples()
        #expect(model.state.value?.habitCount == 8)
    }
}
