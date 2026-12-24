import Foundation
import Testing
@testable import Klang

struct WeightTests {
    @Test func aWeightKeepsTheUnitItWasLiftedIn() throws {
        let lifted = Weight(225, .pounds)
        let restored = try JSONDecoder().decode(Weight.self, from: JSONEncoder().encode(lifted))
        #expect(restored == lifted)
        #expect(WeightFormat.text(restored, in: .pounds) == "225 lb")
        #expect(WeightFormat.text(restored, in: .kilograms) == "102.1 kg")
    }

    @Test func sameLiftInTwoUnitsIsNeitherHeavierNorLighter() {
        let metric = Weight(100, .kilograms), imperial = Weight(220.46, .pounds)
        #expect(metric.isSame(as: imperial))
        #expect(!metric.isHeavier(than: imperial) && !imperial.isHeavier(than: metric))
        #expect(Weight(225, .pounds).isHeavier(than: metric))
    }

    @Test func quarterKilosAreExact() {
        #expect(WeightFormat.number(Weight(41.25, .kilograms), in: .kilograms) == "41.25")
        #expect((0..<80).reduce(0) { total, _ in total + Weight(1.25, .kilograms).hundredths } == 10_000)
    }
}

struct PlateTests {
    private let bar = Weight(20, .kilograms)

    private func side(_ total: Double, _ unit: WeightUnit = .kilograms, bar: Weight? = nil) -> [Double] {
        PlateLoad.solve(total: Weight(total, unit), bar: bar ?? self.bar).perSide.map(\.weight.value)
    }

    @Test func loadsHeaviestFirst() {
        #expect(side(20) == [])
        #expect(side(60) == [20])
        #expect(side(102.5) == [25, 15, 1.25])
        #expect(side(142.5) == [25, 25, 10, 1.25])
        #expect(side(225, .pounds, bar: Weight(45, .pounds)) == [45, 45])
        #expect(side(185, .pounds, bar: Weight(45, .pounds)) == [45, 25])
    }

    @Test(arguments: WeightUnit.allCases)
    func everythingTheDialCanReachIsLoadedExactly(unit: WeightUnit) {
        var preferences = Preferences()
        preferences.unit = unit
        for steps in 0...140 {
            let weight = LoadStepper.nudge(preferences.bar, by: steps, exercise: Fixtures.squat, preferences: preferences)
            #expect(PlateLoad.solve(total: weight, bar: preferences.bar).shortfall.isZero, "\(weight)")
        }
    }

    @Test func reportsWhatPlatesCannotMakeUp() {
        #expect(PlateLoad.solve(total: Weight(61, .kilograms), bar: bar).shortfall == Weight(1, .kilograms))
        #expect(PlateLoad.solve(total: Weight(10, .kilograms), bar: bar).perSide.isEmpty)
    }

    @Test func instructionGroupsPairs() {
        #expect(PlateLoad.solve(total: Weight(142.5, .kilograms), bar: bar).instruction == "2 × 25, 10 and 1.25 each side")
        #expect(PlateLoad.solve(total: bar, bar: bar).instruction == "Empty bar")
    }
}

struct LoadStepperTests {
    private let preferences = Preferences()

    @Test func stepsMatchTheEquipment() {
        #expect(LoadStepper.nudge(Weight(100, .kilograms), by: 1, exercise: Fixtures.squat, preferences: preferences).value == 102.5)
        var pounds = preferences
        pounds.unit = .pounds
        #expect(LoadStepper.nudge(Weight(225, .pounds), by: -1, exercise: Fixtures.squat, preferences: pounds).value == 220)
    }

    @Test func barbellsStopAtTheBarAndBodyweightAtZero() {
        #expect(LoadStepper.nudge(Weight(22.5, .kilograms), by: -9, exercise: Fixtures.squat, preferences: preferences).value == 20)
        #expect(LoadStepper.nudge(.zero(.kilograms), by: -1, exercise: Fixtures.pullUp, preferences: preferences).isZero)
    }

    @Test func anOddWeightLandsOnTheNearestMarkInThatDirection() {
        let odd = Weight(101, .kilograms)
        #expect(LoadStepper.nudge(odd, by: 1, exercise: Fixtures.squat, preferences: preferences).value == 102.5)
        #expect(LoadStepper.nudge(odd, by: -1, exercise: Fixtures.squat, preferences: preferences).value == 100)
    }

    @Test func changingUnitsSnapsToSomethingLoadable() {
        var pounds = preferences
        pounds.unit = .pounds
        #expect(LoadStepper.snap(Weight(100, .kilograms), exercise: Fixtures.squat, preferences: pounds) == Weight(220, .pounds))
    }
}
