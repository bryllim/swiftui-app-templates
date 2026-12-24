import SwiftUI
import UIKit

/// The few moments worth feeling. Generators are kept, because the first tick of a new one comes late.
@MainActor
final class Haptics {
    var isEnabled = true

    private let detent = UIImpactFeedbackGenerator(style: .rigid)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let selection = UISelectionFeedbackGenerator()
    private let outcome = UINotificationFeedbackGenerator()

    /// One line passing on a scale.
    func tick() { if isEnabled { selection.selectionChanged() } }
    /// Something dropping into place: a thing packed, a ring coming to rest.
    func click() { if isEnabled { detent.impactOccurred(intensity: 0.7) } }
    /// Taking hold of the instrument.
    func hold() { if isEnabled { soft.impactOccurred(intensity: 0.5) } }
    /// Every ring in line.
    func aligned() { if isEnabled { outcome.notificationOccurred(.success) } }
    func refused() { if isEnabled { outcome.notificationOccurred(.error) } }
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
