import Foundation

struct Preferences: Codable, Hashable, Sendable {
    var unit: WeightUnit = .kilograms
    /// Remembered per unit, because a 20 kg bar and a 45 lb bar are not the same bar.
    var kilogramBar = Weight(20, .kilograms)
    var poundBar = Weight(45, .pounds)
    var alertsWhenRestEnds = false
    /// The rest a lift is given when it is added to a session. Each lift can then have its own.
    var restForNewLifts: TimeInterval = 120

    var bar: Weight {
        get { unit == .kilograms ? kilogramBar : poundBar }
        set { if newValue.unit == .kilograms { kilogramBar = newValue } else { poundBar = newValue } }
    }

    static func barChoices(for unit: WeightUnit) -> [Weight] {
        let values: [Double] = unit == .kilograms ? [20, 15, 10] : [45, 35, 25]
        return values.map { Weight($0, unit) }
    }
}

extension Preferences {
    /// Anything a file does not mention keeps its default, so a log written before a setting existed still opens.
    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        unit = try values.decodeIfPresent(WeightUnit.self, forKey: .unit) ?? unit
        kilogramBar = try values.decodeIfPresent(Weight.self, forKey: .kilogramBar) ?? kilogramBar
        poundBar = try values.decodeIfPresent(Weight.self, forKey: .poundBar) ?? poundBar
        alertsWhenRestEnds = try values.decodeIfPresent(Bool.self, forKey: .alertsWhenRestEnds) ?? alertsWhenRestEnds
        restForNewLifts = try values.decodeIfPresent(TimeInterval.self, forKey: .restForNewLifts) ?? restForNewLifts
    }
}

/// The rules of the weight dial: what the smallest honest step is, and where it stops.
enum LoadStepper {
    static func floor(for exercise: Exercise, preferences: Preferences) -> Weight {
        exercise.equipment == .barbell ? preferences.bar : .zero(preferences.unit)
    }

    private static let ceilingHundredths = 99_900

    /// Moves by whole steps and lands on the grid, so a converted or odd weight becomes loadable at the first nudge.
    static func nudge(_ weight: Weight, by steps: Int, exercise: Exercise, preferences: Preferences) -> Weight {
        let floor = floor(for: exercise, preferences: preferences)
        let step = exercise.equipment.step(in: preferences.unit).hundredths
        let above = weight.converted(to: preferences.unit).hundredths - floor.hundredths
        let position: Int
        if above % step == 0 || steps == 0 {
            position = Int((Double(above) / Double(step)).rounded()) + steps
        } else {
            // Between two marks: the first step goes to the neighbour in that direction, not past it.
            let below = Int((Double(above) / Double(step)).rounded(.down))
            position = steps > 0 ? below + steps : below + 1 + steps
        }
        let result = floor.hundredths + max(0, position) * step
        return Weight(hundredths: min(result, ceilingHundredths), unit: preferences.unit)
    }

    /// Nearest weight the gym can actually make.
    static func snap(_ weight: Weight, exercise: Exercise, preferences: Preferences) -> Weight {
        nudge(weight, by: 0, exercise: exercise, preferences: preferences)
    }
}
