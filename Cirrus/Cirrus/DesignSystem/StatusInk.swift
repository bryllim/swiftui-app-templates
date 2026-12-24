import SwiftUI

/// Whether the clock and the signal at the top of the screen are white, said by whatever lies behind them. The front one
/// that says anything decides, so the answer goes back by itself when a page or a sheet goes away.
struct StatusInk: PreferenceKey {
    static let defaultValue: Bool? = nil

    static func reduce(value: inout Bool?, nextValue: () -> Bool?) { value = nextValue() ?? value }
}
