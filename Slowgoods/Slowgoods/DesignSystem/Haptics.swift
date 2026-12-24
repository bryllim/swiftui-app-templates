import UIKit

/// Haptics are kept for moments that matter. SwiftUI's `sensoryFeedback` needs a value to watch;
/// most of these happen inside gestures, where a direct call is clearer.
@MainActor
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let selection = UISelectionFeedbackGenerator()
    private static let notice = UINotificationFeedbackGenerator()

    /// A choice, or a stop on the route.
    static func tick() { selection.selectionChanged() }
    /// A control that changed something.
    static func tap() { light.impactOccurred() }
    /// Something landed in the bag.
    static func land() { soft.impactOccurred(intensity: 0.9) }
    static func success() { notice.notificationOccurred(.success) }
    static func refuse() { notice.notificationOccurred(.warning) }
}
