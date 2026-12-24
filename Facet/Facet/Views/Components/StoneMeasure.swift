import CoreGraphics
import Lapidary

/// How much larger than the stone its pictures are.
enum StoneMeasure {
    static let picture = CGFloat(Shot.reach)
    static let cast = CGFloat(Shot.castReach)

    /// Some cuts are taller than they are wide. Drawn a little smaller, all of them take up about the same room.
    static func fit(_ cut: StoneChoice.Cut) -> CGFloat {
        switch cut {
        case .kite, .pear: 0.86
        case .emerald: 0.94
        default: 1
        }
    }
}
