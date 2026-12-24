import SwiftUI
import UIKit

/// The few moments that deserve a touch back. Generators are kept warm because the first tick of a cold one arrives
/// noticeably late.
@MainActor
final class Haptics {
    var isEnabled = true

    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let sharp = UIImpactFeedbackGenerator(style: .rigid)
    private let selection = UISelectionFeedbackGenerator()
    private let outcome = UINotificationFeedbackGenerator()

    /// A word has turned over.
    func turned() {
        guard isEnabled else { return }
        soft.impactOccurred(intensity: 0.6)
        sharp.prepare()
    }

    /// A drag has gone far enough to count, or a new stone has come forward.
    func tick() {
        guard isEnabled else { return }
        selection.selectionChanged()
    }

    /// Light going into the stone: hard and small, like a tap on glass.
    func lit() {
        guard isEnabled else { return }
        sharp.impactOccurred(intensity: 0.8)
    }

    /// The word stays matt.
    func dulled() {
        guard isEnabled else { return }
        soft.impactOccurred(intensity: 0.4)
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
