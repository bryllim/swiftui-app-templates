import Foundation
import Testing
@testable import Lumen

struct StorageTests {
    @Test func everythingSurvivesARelaunch() async throws {
        let url = Stage.temporaryFile()
        let first = FileHabitRepository(url: url) { Journal() }
        var habit = Stage.habit("Read ten pages", .weekdays([.monday, .friday]), since: 40, goal: Goal(amount: 10, unit: "pages"), lit: [0, 6, 10])
        habit.pause(from: Stage.today - 30)
        habit.resume(on: Stage.today - 20)
        habit.reschedule(to: .timesPerWeek(3), from: Stage.today - 3)
        habit.setAmount(3, on: Stage.today - 1, at: Date(timeIntervalSince1970: 900))
        habit.addNote(HabitNote(day: Stage.today, writtenAt: Date(timeIntervalSince1970: 1_000), text: "Émile, chapter 2 \u{1F56F}"))
        try await first.add(habit)
        try await first.updateSettings { ($0.rolloverHour, $0.firstWeekday, $0.appearance) = (5, .sunday, .light) }

        let relaunched = FileHabitRepository(url: url) { SampleJournal.make(today: Stage.today) }
        let journal = try await relaunched.journal()
        #expect(journal == (try await first.journal()))
        #expect(journal.habits == [habit])
        #expect(journal.settings.rolloverHour == 5)

        try await relaunched.delete(habit.id)
        let again = FileHabitRepository(url: url) { SampleJournal.make(today: Stage.today) }
        #expect(try await again.journal().habits.isEmpty, "the samples must not come back")
    }

    @Test func theFirstLaunchIsSeededOnce() async throws {
        let url = Stage.temporaryFile()
        let journal = try await FileHabitRepository(url: url) { SampleJournal.make(today: Stage.today) }.journal()
        #expect(journal.habits.count == 8)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test func aDamagedFileIsReportedAndNeverOverwritten() async throws {
        let url = Stage.temporaryFile()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let damaged = Data("{ not a journal".utf8)
        try damaged.write(to: url)
        let repository = FileHabitRepository(url: url) { Journal() }
        await #expect(throws: RepositoryError.unreadable) { try await repository.journal() }
        await #expect(throws: RepositoryError.unreadable) { try await repository.add(Stage.habit()) }
        #expect(try Data(contentsOf: url) == damaged)
    }

    @Test func aFileFromANewerVersionIsLeftAlone() async throws {
        let url = Stage.temporaryFile()
        let newer = Journal(version: Journal.currentVersion + 1, habits: [Stage.habit()])
        _ = try await FileHabitRepository(url: url) { newer }.journal()
        let before = try Data(contentsOf: url)
        let repository = FileHabitRepository(url: url) { Journal() }
        await #expect(throws: RepositoryError.fromNewerVersion) { try await repository.delete(newer.habits[0].id) }
        #expect(try Data(contentsOf: url) == before)
    }

    @Test func aFailedWriteChangesNothing() async throws {
        let url = Stage.temporaryFile()
        let repository = FileHabitRepository(url: url) { Journal() }
        _ = try await repository.journal()
        // A folder where the file should be makes the write fail for real.
        try FileManager.default.removeItem(at: url)
        try FileManager.default.createDirectory(at: url.appending(path: "blocked"), withIntermediateDirectories: true)
        await #expect(throws: RepositoryError.unwritable) { try await repository.add(Stage.habit()) }
        #expect(try await repository.journal().habits.isEmpty)
    }

    @Test func simultaneousEditsBothLand() async throws {
        let habit = Stage.habit()
        let repository = FileHabitRepository(url: Stage.temporaryFile()) { Journal(habits: [habit]) }
        try await withThrowingTaskGroup(of: Void.self) { group in
            for offset in 0..<20 {
                group.addTask { try await repository.update(habit.id) { $0.light(on: Stage.today - offset % 6, at: .now) } }
                group.addTask { try await repository.update(habit.id) { $0.addNote(HabitNote(day: Stage.today, writtenAt: .now, text: "\(offset)")) } }
            }
            try await group.waitForAll()
        }
        let saved = try #require(try await repository.journal().habit(habit.id))
        #expect(saved.lightings.count == 6)
        #expect(saved.notes.count == 20)
    }

    @Test func theSamplesAreBelievable() {
        let journal = SampleJournal.make(today: Stage.today, timeZone: Stage.zone)
        let histories = journal.habits.map { HabitHistory($0, today: Stage.today, firstWeekday: .monday) }
        #expect(Set(journal.habits.map(\.part)).count == DayPart.allCases.count)
        #expect(histories.allSatisfy { $0.totalLit > 5 && $0.runs.best.length >= $0.runs.current.length })
        #expect(journal.habits.contains { $0.isPaused(on: Stage.today) })
        #expect(journal.habits.allSatisfy { $0.lightings.keys.allSatisfy { $0 <= Stage.today } })
    }

    @Test func theSamplesFillTheYear() throws {
        let today = Day(2026, 12, 24)
        let journal = SampleJournal.make(today: today, timeZone: Stage.zone)
        let again = SampleJournal.make(today: today, timeZone: Stage.zone)
        #expect(journal.habits.map(\.lightings) == again.habits.map(\.lightings), "the same date gives the same history")
        let starts = journal.habits.map(\.startedOn)
        let first = try #require(starts.min())
        #expect(first >= Day(2026, 1, 1) && first <= Day(2026, 1, 10))
        #expect(Set(starts.map(\.month)).count >= 5, "habits are taken up through the year, not all at once")

        let histories = journal.habits.map { HabitHistory($0, today: today, firstWeekday: .monday) }
        let weeks = stride(from: 0, to: today - first - 7, by: 7).map { start in
            let days = (0..<7).map { DaySummary(day: first + start + $0, histories: histories) }
            return Double(days.reduce(0) { $0 + $1.lit }) / Double(max(days.reduce(0) { $0 + $1.due }, 1))
        }
        #expect(weeks.allSatisfy { $0 > 0.1 }, "no week is dark: \(weeks)")
        #expect((1...5).contains(weeks.count { $0 < 0.55 }), "a couple are thin: \(weeks)")
        #expect(weeks.reduce(0, +) / Double(weeks.count) > 0.8)
    }
}
