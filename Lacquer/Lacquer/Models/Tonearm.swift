import Foundation

/// The arm as geometry: a pivot beside the record and a needle that swings across it in an arc.
/// Lengths are in record radii. Angles are in radians, 0 pointing at the spindle and growing towards the rim.
struct Tonearm: Sendable, Hashable {
    /// From the spindle to the pivot.
    var reach = 1.355
    /// From the pivot to the needle. A little longer than `reach`, so that the head stays nearly in line with the groove.
    var length = 1.45

    static let standard = Tonearm()

    /// Clear of the record, where the arm waits.
    var parked: Double { angle(at: 1) + 0.13 }

    /// The angle that puts the needle a given distance from the spindle.
    func angle(at radius: Double) -> Double {
        let cosine = (reach * reach + length * length - radius * radius) / (2 * reach * length)
        return acos(min(max(cosine, -1), 1))
    }

    /// How far from the spindle the needle is at an angle.
    func radius(at angle: Double) -> Double {
        (reach * reach + length * length - 2 * reach * length * cos(angle)).squareRoot()
    }
}

/// Turning speeds. The music is cut for 33, so 45 plays it faster and higher, as a real deck would.
enum Speed: String, Sendable, Hashable, Codable, CaseIterable {
    case thirtyThree = "33", fortyFive = "45"

    var rate: Double { self == .thirtyThree ? 1 : 1.35 }

    /// Degrees a second at 33 and a third turns a minute.
    static let degreesPerSecond = 200.0
}
