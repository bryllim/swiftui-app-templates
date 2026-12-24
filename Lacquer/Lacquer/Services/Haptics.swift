import UIKit

/// Taps in the hand, each tied to something you can see land.
@MainActor
final class Haptics {
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let select = UISelectionFeedbackGenerator()

    /// A record has turned to face you.
    func pass() { select.selectionChanged() }
    /// The needle touches down.
    func needle() { soft.impactOccurred(intensity: 0.7) }
    /// The needle crosses from one track into another.
    func gap() { light.impactOccurred(intensity: 0.5) }
}
