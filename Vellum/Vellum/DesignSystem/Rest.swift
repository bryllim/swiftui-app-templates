import SwiftUI

extension EnvironmentValues {
    /// Something lies over this part of the screen, so nobody can see it move.
    @Entry var isCovered = false

    /// Nothing should move by itself: it's out of sight, the app isn't in front, or motion has been turned down.
    var isAtRest: Bool { isCovered || accessibilityReduceMotion || scenePhase != .active }
}
