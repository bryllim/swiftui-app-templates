import Foundation
import Testing
@testable import Klang

struct OneRepMaxTests {
    @Test func usesEpley() throws {
        let estimate = try #require(OneRepMax.estimate(weight: Weight(100, .kilograms), reps: 5))
        #expect(abs(estimate - 116.6667) < 0.001)
    }

    @Test func aSingleIsWorthExactlyWhatWasLifted() {
        #expect(OneRepMax.estimate(weight: Weight(140, .kilograms), reps: 1) == 140)
    }

    @Test func refusesToGuessFromLongSetsOrNoWeight() {
        #expect(OneRepMax.estimate(weight: Weight(60, .kilograms), reps: 12) != nil)
        #expect(OneRepMax.estimate(weight: Weight(60, .kilograms), reps: 13) == nil)
        #expect(OneRepMax.estimate(weight: Weight(60, .kilograms), reps: 0) == nil)
        #expect(OneRepMax.estimate(weight: .zero(.kilograms), reps: 8) == nil)
    }
}

struct RecordTests {
    private let may1 = Fixtures.date(2026, 5, 1), may8 = Fixtures.date(2026, 5, 8), may15 = Fixtures.date(2026, 5, 15)

    @Test func theFirstSessionIsABaselineNotARecord() {
        let sets = [Fixtures.set(100, 5), Fixtures.set(110, 5)]
        #expect(RecordBook.recordSets(in: [Fixtures.session(may1, sets)]).isEmpty)
    }

    @Test func heavierIsARecordAndATieIsNot() {
        let tie = Fixtures.set(100, 5), heavier = Fixtures.set(105, 5)
        let records = RecordBook.recordSets(in: [
            Fixtures.session(may1, [Fixtures.set(100, 5)]), Fixtures.session(may8, [tie, heavier])
        ])
        #expect(records[tie.id] == nil)
        #expect(records[heavier.id] == [.heaviest, .estimatedMax])
    }

    @Test func moreRepsAtTheSameWeightOnlyRaisesTheEstimate() {
        let set = Fixtures.set(100, 7)
        let records = RecordBook.recordSets(in: [Fixtures.session(may1, [Fixtures.set(100, 5)]), Fixtures.session(may8, [set])])
        #expect(records[set.id] == [.estimatedMax])
    }

    @Test func aHeavySingleCanBeHeaviestWithoutBeingTheBestEstimate() {
        let single = Fixtures.set(110, 1)
        let records = RecordBook.recordSets(in: [Fixtures.session(may1, [Fixtures.set(100, 5)]), Fixtures.session(may8, [single])])
        #expect(records[single.id] == [.heaviest])
    }

    @Test func switchingUnitsDoesNotInventARecord() {
        let same = Fixtures.set(220.46, 5, unit: .pounds)
        let records = RecordBook.recordSets(in: [Fixtures.session(may1, [Fixtures.set(100, 5)]), Fixtures.session(may8, [same])])
        #expect(records.isEmpty)
    }

    @Test func repsOnlyCountWithNoAddedWeight() {
        let more = Fixtures.set(0, 10)
        let records = RecordBook.recordSets(in: [
            Fixtures.session(may1, exercise: Fixtures.pullUp, [Fixtures.set(0, 8)]),
            Fixtures.session(may8, exercise: Fixtures.pullUp, [more])
        ])
        #expect(records[more.id] == [.mostReps])
    }

    @Test func aFailedSetWithNoRepsBreaksNothing() {
        let failed = Fixtures.set(200, 0)
        let records = RecordBook.recordSets(in: [Fixtures.session(may1, [Fixtures.set(100, 5)]), Fixtures.session(may8, [failed])])
        #expect(records.isEmpty)
        #expect(RecordBook.book(for: "back-squat", in: [Fixtures.session(may8, [failed])]).heaviest == nil)
    }

    @Test func deletingASessionHandsItsRecordBack() {
        let first = Fixtures.session(may1, [Fixtures.set(100, 5)])
        let big = Fixtures.session(may8, [Fixtures.set(120, 5)])
        let later = Fixtures.set(110, 5)
        let last = Fixtures.session(may15, [later])
        #expect(RecordBook.recordSets(in: [last, first, big])[later.id] == nil)
        #expect(RecordBook.recordSets(in: [last, first])[later.id] == [.heaviest, .estimatedMax])
    }
}

struct PlannerTests {
    private let rival = Fixtures.set(100, 5)

    @Test(arguments: [(102.5, 5, Standing.ahead), (100, 5, .level), (100, 6, .ahead), (97.5, 5, .behind),
                      (100, 4, .behind), (110, 4, .ahead), (102.5, 2, .behind), (90, 10, .ahead)])
    func standing(weight: Double, reps: Int, expected: Standing) {
        #expect(SessionPlanner.standing(weight: Weight(weight, .kilograms), reps: reps, against: rival) == expected)
    }

    @Test func rivalIsTheSameSetLastTimeOrTheLastOne() {
        let sets = [Fixtures.set(100, 5), Fixtures.set(102.5, 4)]
        let history = [Fixtures.session(Fixtures.noon, sets)]
        #expect(SessionPlanner.rival(forSet: 0, of: "back-squat", in: history) == sets[0])
        #expect(SessionPlanner.rival(forSet: 5, of: "back-squat", in: history) == sets[1])
        #expect(SessionPlanner.rival(forSet: 0, of: "deadlift", in: history) == nil)
    }

    @Test func effortRunsFromEasyToEverything() {
        var book = RecordBook()
        book.add(Fixtures.set(100, 5))
        func effort(_ weight: Double) -> Double { SessionPlanner.effort(weight: Weight(weight, .kilograms), reps: 5, book: book) }
        #expect(effort(40) == 0)
        #expect(effort(80) > 0.4 && effort(80) < 0.6)
        #expect(effort(100) == 1 && effort(150) == 1)
    }

    @Test func nextExerciseWrapsRoundToSkippedOnes() {
        var session = Session(routine: Fixtures.routine(sets: 1), startedAt: Fixtures.noon)
        #expect(SessionPlanner.nextIncomplete(after: 0, in: session) == 0)
        session.exercises[1].sets = [Fixtures.set(0, 8)]
        #expect(SessionPlanner.nextIncomplete(after: 1, in: session) == 0)
        session.exercises[0].sets = [Fixtures.set(100, 5)]
        #expect(SessionPlanner.nextIncomplete(after: 0, in: session) == nil)
    }
}
