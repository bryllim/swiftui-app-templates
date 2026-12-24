import Foundation
import Observation

/// Something that was just changed, as it was before.
enum Before: Hashable, Sendable {
    case session(Session)
    case project(Project)
}

/// One brief line for the whole app: something failed while the screen itself is fine, or something was
/// changed and can still be put back.
@MainActor
@Observable
final class NoticeViewModel {
    struct Notice: Identifiable, Hashable, Sendable {
        let id = UUID()
        var text: String
        var before: Before?
    }

    private(set) var current: Notice?
    private let repository: any GardenRepository

    init(repository: any GardenRepository) {
        self.repository = repository
    }

    func say(_ text: String) { current = Notice(text: text) }

    func offerUndo(_ text: String, to before: Before) { current = Notice(text: text, before: before) }

    /// - Parameter id: The notice whose time is up. A newer one stays.
    func dismiss(_ id: Notice.ID) {
        if current?.id == id { current = nil }
    }

    func undo() async {
        guard let before = current?.before else { return }
        current = nil
        do {
            try await repository.update { garden in
                switch before {
                case .session(let session): garden.restore(session)
                case .project(let project): garden.restore(project)
                }
            }
        } catch {
            // Offered again, because it may work the next time.
            offerUndo("That couldn't be put back.", to: before)
        }
    }
}
