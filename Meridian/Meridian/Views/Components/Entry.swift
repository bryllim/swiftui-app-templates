import SwiftUI
import UIKit

/// What is being typed, so that the keyboard suits it.
enum Entry: Hashable, Sendable {
    case sentence, name, code, amount, search
}

extension View {
    func entry(_ entry: Entry) -> some View {
        keyboardType(entry == .amount ? .decimalPad : .default)
            .textInputAutocapitalization(entry == .code ? .characters : (entry == .name ? .words : (entry == .search ? .never : .sentences)))
            .autocorrectionDisabled(entry != .sentence)
            .submitLabel(entry == .search ? .search : .done)
    }
}
