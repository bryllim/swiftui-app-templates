import SwiftUI

extension View {
    /// Takes a covered screen out of VoiceOver's reach. Hiding a container on its own leaves the elements inside it
    /// reachable, so they are folded into one element first and that one is hidden.
    func hiddenFromVoiceOver(_ isHidden: Bool) -> some View {
        accessibilityElement(children: isHidden ? .ignore : .contain).accessibilityHidden(isHidden)
    }
}
