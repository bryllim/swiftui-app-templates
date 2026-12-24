import Foundation

/// Everything Basalt remembers.
struct Garden: Codable, Hashable, Sendable {
    static let currentVersion = 1

    var version = Garden.currentVersion
    var projects: [Project] = []
    var sessions: [Session] = []
    var running: Running?
    /// What the next session is for.
    var chosen: Project.ID?
    var settings = BasaltSettings()

    /// The ones that can be worked on, in the order they were added.
    var openProjects: [Project] { projects.filter { !$0.isArchived } }

    var chosenProject: Project? { openProjects.first { $0.id == chosen } ?? openProjects.first }

    func project(_ id: Project.ID) -> Project? { projects.first { $0.id == id } }

    /// The stone the next project gets: the one used least, so no two look alike until they must.
    var nextStone: Pebble {
        let used = Dictionary(grouping: openProjects, by: \.stone).mapValues(\.count)
        return Pebble.allCases.min { used[$0, default: 0] < used[$1, default: 0] } ?? .egg
    }

    /// Puts a session back the way it was, whether it was changed or deleted in between.
    mutating func restore(_ session: Session) {
        if let index = sessions.firstIndex(where: { $0.id == session.id }) { sessions[index] = session } else { sessions.append(session) }
    }

    mutating func restore(_ project: Project) {
        if let index = projects.firstIndex(where: { $0.id == project.id }) { projects[index] = project } else { projects.append(project) }
    }
}
