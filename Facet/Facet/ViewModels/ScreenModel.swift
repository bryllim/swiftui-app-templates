import Foundation

/// Shared by every view model that shows part of the library: load once, then reload whenever anything in it
/// changes, for as long as the screen lives.
@MainActor
protocol ScreenModel: AnyObject {
    var repository: any LibraryRepository { get }
    func load() async
}

extension ScreenModel {
    func observe() async {
        // Subscribing first means a change made during the first load is not missed.
        let changes = await repository.changes()
        await load()
        for await _ in changes {
            await load()
        }
    }
}
