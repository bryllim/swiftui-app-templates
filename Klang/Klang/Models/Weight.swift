import Foundation

enum WeightUnit: String, Codable, CaseIterable, Sendable {
    case kilograms, pounds

    var symbol: String { self == .kilograms ? "kg" : "lb" }
    var name: String { self == .kilograms ? "Kilograms" : "Pounds" }

    static let kilogramsPerPound = 0.45359237
}

/// A weight in the unit it was lifted in.
///
/// Storing one canonical unit would turn a 225 lb plate day into 224.9 after a round trip, so the value keeps
/// its own unit and is only converted to be shown or compared. Values are held in hundredths, which makes
/// 1.25 kg steps exact.
struct Weight: Codable, Hashable, Sendable {
    let hundredths: Int
    let unit: WeightUnit

    init(_ value: Double, _ unit: WeightUnit) {
        hundredths = Int((value * 100).rounded())
        self.unit = unit
    }

    init(hundredths: Int, unit: WeightUnit) {
        self.hundredths = hundredths
        self.unit = unit
    }

    var value: Double { Double(hundredths) / 100 }

    var inKilograms: Double {
        unit == .kilograms ? value : value * WeightUnit.kilogramsPerPound
    }

    func value(in target: WeightUnit) -> Double {
        guard target != unit else { return value }
        return target == .kilograms ? inKilograms : value / WeightUnit.kilogramsPerPound
    }

    func converted(to target: WeightUnit) -> Weight {
        target == unit ? self : Weight(value(in: target), target)
    }

    /// Heavier by more than a rounding error. 100 kg and 220.46 lb are the same lift.
    func isHeavier(than other: Weight) -> Bool {
        inKilograms > other.inKilograms + Self.tolerance
    }

    func isSame(as other: Weight) -> Bool {
        abs(inKilograms - other.inKilograms) <= Self.tolerance
    }

    static let tolerance = 0.05
    static func zero(_ unit: WeightUnit) -> Weight { Weight(hundredths: 0, unit: unit) }
    var isZero: Bool { hundredths == 0 }
}

/// Weight formatting lives in one place so "102.5" is never "102.50" on another screen.
enum WeightFormat {
    /// "102.5", "100", "1.25". Converted values are rounded to a tenth.
    static func number(_ weight: Weight, in unit: WeightUnit) -> String {
        let places = weight.unit == unit ? 2 : 1
        return weight.value(in: unit).formatted(.number.precision(.fractionLength(0...places)).grouping(.never))
    }

    static func text(_ weight: Weight, in unit: WeightUnit) -> String {
        "\(number(weight, in: unit)) \(unit.symbol)"
    }

    /// Totals are whole numbers with a thousands separator: nobody loads half a kilo of volume.
    static func total(kilograms: Double, in unit: WeightUnit) -> String {
        let value = unit == .kilograms ? kilograms : kilograms / WeightUnit.kilogramsPerPound
        return value.formatted(.number.precision(.fractionLength(0)))
    }

    static func estimate(kilograms: Double, in unit: WeightUnit) -> String {
        let value = unit == .kilograms ? kilograms : kilograms / WeightUnit.kilogramsPerPound
        return value.formatted(.number.precision(.fractionLength(0...1)).grouping(.never))
    }
}
