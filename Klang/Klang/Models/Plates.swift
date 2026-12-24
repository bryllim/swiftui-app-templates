import Foundation

struct Plate: Hashable, Sendable {
    let weight: Weight

    var label: String { WeightFormat.number(weight, in: weight.unit) }

    /// What an ordinary gym has a pair or more of, heaviest first.
    static func rack(for unit: WeightUnit) -> [Plate] {
        let weights: [Double] = unit == .kilograms ? [25, 20, 15, 10, 5, 2.5, 1.25] : [45, 35, 25, 10, 5, 2.5]
        return weights.map { Plate(weight: Weight($0, unit)) }
    }
}

/// What to put on each end of the bar.
struct PlateLoad: Hashable, Sendable {
    let bar: Weight
    /// One side, heaviest first, which is also the order they go on.
    let perSide: [Plate]
    /// Weight that no pair of plates can make up. Zero for anything the dial can reach.
    let shortfall: Weight

    /// Greedy is exact here: from the smallest up, each plate is reachable from the ones below it, so
    /// taking the largest that fits never strands a loadable remainder.
    static func solve(total: Weight, bar: Weight) -> PlateLoad {
        let unit = bar.unit
        let target = total.converted(to: unit)
        var side = max(0, target.hundredths - bar.hundredths) / 2
        var plates: [Plate] = []
        for plate in Plate.rack(for: unit) {
            while side >= plate.weight.hundredths {
                plates.append(plate)
                side -= plate.weight.hundredths
            }
        }
        let loaded = bar.hundredths + 2 * plates.reduce(0) { $0 + $1.weight.hundredths }
        return PlateLoad(bar: bar, perSide: plates,
                         shortfall: Weight(hundredths: max(0, target.hundredths - loaded), unit: unit))
    }

    /// "25, 10 and 2.5 each side", grouped so two 20s read as "2 × 20".
    var instruction: String {
        guard !perSide.isEmpty else { return "Empty bar" }
        var groups: [(plate: Plate, count: Int)] = []
        for plate in perSide {
            if groups.last?.plate == plate { groups[groups.count - 1].count += 1 } else { groups.append((plate, 1)) }
        }
        let words = groups.map { $0.count > 1 ? "\($0.count) × \($0.plate.label)" : $0.plate.label }
        return words.formatted(.list(type: .and).locale(Locale(identifier: "en_GB"))) + " each side"
    }
}
