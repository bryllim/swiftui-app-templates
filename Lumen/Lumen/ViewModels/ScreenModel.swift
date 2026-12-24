import Foundation

/// Shared by every view model that shows part of the journal: load once, then
/// reload whenever anything in the journal changes, for as long as the screen lives.
@MainActor
protocol ScreenModel: AnyObject {
    var repository: any HabitRepository { get }
    func load() async
}

extension ScreenModel {
    func observe() async {
        // Subscribing first means a change made during the initial load is not missed.
        let changes = await repository.changes()
        await load()
        for await _ in changes {
            await load()
        }
    }
}

/// A brief message about something that failed without taking the screen down.
struct Notice: Identifiable, Hashable, Sendable {
    let id: UUID
    var text: String

    init(_ text: String) {
        id = UUID()
        self.text = text
    }
}
