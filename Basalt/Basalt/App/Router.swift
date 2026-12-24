import Observation

/// The places in the app. The stone is home; the garden and the patterns are reached from the marks on either
/// side of it, and the other two from home's upper corner.
enum Place: String, Hashable, CaseIterable, Sendable {
    case home, garden, patterns, projects, settings

    var title: String {
        switch self {
        case .home: "Focus"
        case .garden: "Garden"
        case .patterns: "Patterns"
        case .projects: "Projects"
        case .settings: "Settings"
        }
    }
}

enum SheetRoute: Hashable, Identifiable, Sendable {
    case session(Session.ID)
    /// Only the note of a session that has just ended.
    case note(Session.ID)
    case project(ProjectFormViewModel.Mode)
    case gardenFilter
    /// Whether to leave a damaged garden behind.
    case startOver

    var id: Self { self }
}

@MainActor
@Observable
final class Router {
    var place = Place.home
    var isChoosingProject = false
    var sheet: SheetRoute?
}
