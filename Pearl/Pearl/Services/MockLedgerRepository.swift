import Foundation

/// An in-memory ledger for previews, tests and the debug launch arguments.
/// It can be told to be slow, empty, or to fail a set number of times before it recovers.
actor MockLedgerRepository: LedgerRepository {
    enum Behaviour: Sendable {
        case normal
        /// Never answers, so the loading state stays put to be looked at.
        case stalled
        case failing(LoadFailure, times: Int)
    }

    private var stored: Ledger
    private var behaviour: Behaviour
    private var failsSaves: Bool
    private var broadcast = LedgerBroadcast()

    init(_ ledger: Ledger, behaviour: Behaviour = .normal, failsSaves: Bool = false) {
        stored = ledger
        self.behaviour = behaviour
        self.failsSaves = failsSaves
    }

    func ledger() async throws -> Ledger {
        switch behaviour {
        case .normal:
            return stored
        case .stalled:
            try await Task.sleep(for: .seconds(86_400))
            return stored
        case .failing(let failure, let times):
            behaviour = times > 1 ? .failing(failure, times: times - 1) : .normal
            throw failure
        }
    }

    @discardableResult
    func apply(_ change: LedgerChange) async throws -> Ledger {
        if failsSaves { throw LoadFailure.unavailable }
        stored.apply(change)
        broadcast.send(stored)
        return stored
    }

    func updates() async -> AsyncStream<Ledger> {
        broadcast.listen { [weak self] id in
            Task { await self?.stopListening(id) }
        }
    }

    func startOver() async throws {
        behaviour = .normal
        stored = .blank()
        broadcast.send(stored)
    }

    func setFailsSaves(_ fails: Bool) { failsSaves = fails }

    private func stopListening(_ id: UUID) { broadcast.remove(id) }
}
