import SwiftUI
import UIKit

/// The few moments that deserve a touch back. The generators are kept warm, because the first tick of a cold one
/// arrives noticeably late.
@MainActor
final class Haptics {
    private let selection = UISelectionFeedbackGenerator()
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let outcome = UINotificationFeedbackGenerator()

    func ready() { selection.prepare() }
    /// An hour going by on the ruler.
    func tick() { selection.selectionChanged() }
    /// Midnight going by, or coming back to now.
    func settle() { soft.impactOccurred(intensity: 0.6) }
    func refused() { outcome.notificationOccurred(.error) }
}

private struct HapticsKey: EnvironmentKey {
    static let defaultValue: Haptics? = nil
}

extension EnvironmentValues {
    /// Nil in previews, where there is nothing to feel.
    var haptics: Haptics? {
        get { self[HapticsKey.self] }
        set { self[HapticsKey.self] = newValue }
    }
}
