import SwiftUI
import UIKit

/// The few moments that deserve a touch back. Generators are kept warm because the first tick of a
/// cold one arrives noticeably late.
@MainActor
final class Haptics {
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let firm = UIImpactFeedbackGenerator(style: .rigid)
    private let selection = UISelectionFeedbackGenerator()
    private let outcome = UINotificationFeedbackGenerator()

    /// One ring more or less. Every fifth is felt a little harder, so the dial can be set by touch.
    func ring(isFifth: Bool) {
        if isFifth { firm.impactOccurred(intensity: 0.6) } else { selection.selectionChanged() }
    }

    /// The stone has been touched, or let go.
    func press() {
        soft.impactOccurred(intensity: 0.6)
        firm.prepare()
    }

    /// The first groove is cut, or a session has been ended by hand.
    func set() {
        firm.impactOccurred(intensity: 0.9)
    }

    func finished() {
        outcome.notificationOccurred(.success)
    }

    /// Something could not be saved.
    func refused() {
        outcome.notificationOccurred(.error)
    }
}

private struct HapticsKey: EnvironmentKey {
    static let defaultValue: Haptics? = nil
}

extension EnvironmentValues {
    /// `nil` in previews, where there is nothing to feel.
    var haptics: Haptics? {
        get { self[HapticsKey.self] }
        set { self[HapticsKey.self] = newValue }
    }
}
