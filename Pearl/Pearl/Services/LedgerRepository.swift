import Foundation

/// Where the ledger lives. Swap this for a synced or server-backed store and nothing above it changes.
protocol LedgerRepository: Sendable {
    /// Reads the current ledger. Throws `LoadFailure`.
    func ledger() async throws -> Ledger

    /// Applies one edit, stores the result and tells everyone listening. If storing fails
    /// nothing changes and the error is thrown.
    @discardableResult
    func apply(_ change: LedgerChange) async throws -> Ledger

    /// Every ledger saved from now on.
    func updates() async -> AsyncStream<Ledger>

    /// Puts an unreadable ledger to one side (it is kept, not deleted) and begins a blank one.
    func startOver() async throws
}

/// Hands each saved ledger to every open screen.
struct LedgerBroadcast {
    private var listeners: [UUID: AsyncStream<Ledger>.Continuation] = [:]

    mutating func listen(onEnd: @escaping @Sendable (UUID) -> Void) -> AsyncStream<Ledger> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: Ledger.self, bufferingPolicy: .bufferingNewest(1))
        continuation.onTermination = { _ in onEnd(id) }
        listeners[id] = continuation
        return stream
    }

    mutating func remove(_ id: UUID) { listeners[id] = nil }

    func send(_ ledger: Ledger) {
        for listener in listeners.values { listener.yield(ledger) }
    }
}
