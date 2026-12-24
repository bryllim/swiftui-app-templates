import SwiftUI
import UIKit

/// The few moments that deserve a touch back. Generators are kept warm because the
/// first tick of a cold one arrives noticeably late.
@MainActor
final class Haptics {
    var isEnabled = true

    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let firm = UIImpactFeedbackGenerator(style: .rigid)
    private let selection = UISelectionFeedbackGenerator()
    private let outcome = UINotificationFeedbackGenerator()

    /// A finger has found an unlit habit.
    func kindle() {
        guard isEnabled else { return }
        soft.impactOccurred(intensity: 0.45)
        firm.prepare()
    }

    /// The habit catches.
    func caught() {
        guard isEnabled else { return }
        firm.impactOccurred(intensity: 0.9)
    }

    /// The habit goes out.
    func putOut() {
        guard isEnabled else { return }
        soft.impactOccurred(intensity: 0.7)
    }

    /// One step along a chart, a dial or a list.
    func tick() {
        guard isEnabled else { return }
        selection.selectionChanged()
    }

    func everythingLit() {
        guard isEnabled else { return }
        outcome.notificationOccurred(.success)
    }

    func refused() {
        guard isEnabled else { return }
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
