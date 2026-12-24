import SwiftUI

extension View {
    /// No capital at the start and no corrections: whether a word has one is part of knowing it.
    func plainKeyboard() -> some View {
        textInputAutocapitalization(.never).autocorrectionDisabled()
    }
}
