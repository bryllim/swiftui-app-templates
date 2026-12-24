import Foundation

/// The loading behaviour every screen shares: load once, keep listening, retry on request.
@MainActor
protocol LedgerScreenModel: AnyObject {
    associatedtype Value: Sendable
    var repository: any LedgerRepository { get }
    var state: LoadState<Value> { get set }

    /// Turns a ledger into what this screen shows.
    func state(for ledger: Ledger) -> LoadState<Value>
}

extension LedgerScreenModel {
    /// Loads, then follows every later edit until the calling task is cancelled.
    func run() async {
        // Listening starts before loading, so an edit made in between is not missed.
        let updates = await repository.updates()
        await load()
        for await ledger in updates { state = state(for: ledger) }
    }

    /// Keeps what is on screen while reloading. Only a first load or a retry shows as loading.
    func load() async {
        if state.value == nil { state = .loading }
        do {
            state = state(for: try await repository.ledger())
        } catch is CancellationError {
            return
        } catch {
            state = .failed(error as? LoadFailure ?? .unavailable)
        }
    }

    /// Works the screen out again for a new day. Screens that have not loaded yet are left alone.
    func refresh() async {
        if state.value != nil { await load() }
    }

    func startOver() async {
        do {
            try await repository.startOver()
            await load()
        } catch {
            state = .failed(.unavailable)
        }
    }
}
