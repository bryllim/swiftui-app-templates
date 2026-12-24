import SwiftUI

extension View {
    /// Takes a covered part of the screen out of the accessibility tree while keeping it
    /// on screen. Hiding a container alone leaves the controls inside it reachable, so
    /// they are folded into one element first and that is what gets hidden.
    func hiddenFromVoiceOver(_ isHidden: Bool) -> some View {
        accessibilityElement(children: isHidden ? .ignore : .contain)
            .accessibilityHidden(isHidden)
    }
}
