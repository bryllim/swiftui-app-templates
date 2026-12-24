import Observation

/// What is open over the home screen.
@MainActor
@Observable
final class Router {
    /// The page of places covers the window.
    var showsPlaces = false
    enum Sheet: Hashable { case search, settings, startOver }
    /// One sheet at a time, over whichever page is showing.
    var sheet: Sheet?
    /// Home starts pulled up to its detail. Used once, by launch arguments.
    var opensDetail = false
}
