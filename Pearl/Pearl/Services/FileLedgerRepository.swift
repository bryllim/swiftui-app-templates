import Foundation

/// Keeps the ledger in one JSON file. A budget is a few thousand short rows at most,
/// so rewriting it atomically on each edit is quick and can never leave half an edit behind.
actor FileLedgerRepository: LedgerRepository {
    private let url: URL
    /// Builds the first ledger on a fresh install.
    private let firstLedger: @Sendable () -> Ledger
    private var cached: Ledger?
    private var broadcast = LedgerBroadcast()

    init(url: URL, firstLedger: @escaping @Sendable () -> Ledger) {
        self.url = url
        self.firstLedger = firstLedger
    }

    static var defaultURL: URL {
        URL.applicationSupportDirectory.appending(path: "Pearl/ledger.json")
    }

    func ledger() async throws -> Ledger {
        if let cached { return cached }
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
            let ledger = firstLedger()
            try store(ledger)
            return ledger
        }
        guard let data = try? Data(contentsOf: url) else { throw LoadFailure.unavailable }
        guard let ledger = try? JSONDecoder().decode(Ledger.self, from: data),
              ledger.version <= Ledger.currentVersion
        else { throw LoadFailure.unreadable }
        cached = ledger
        return ledger
    }

    @discardableResult
    func apply(_ change: LedgerChange) async throws -> Ledger {
        let ledger = try await ledger().applying(change)
        try store(ledger)
        broadcast.send(ledger)
        return ledger
    }

    func updates() async -> AsyncStream<Ledger> {
        broadcast.listen { [weak self] id in
            Task { await self?.stopListening(id) }
        }
    }

    func startOver() async throws {
        let stamp = Int(Date().timeIntervalSince1970)
        let aside = url.deletingLastPathComponent().appending(path: "ledger-unreadable-\(stamp).json")
        if FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
            try FileManager.default.moveItem(at: url, to: aside)
        }
        let ledger = Ledger.blank()
        try store(ledger)
        broadcast.send(ledger)
    }

    private func stopListening(_ id: UUID) { broadcast.remove(id) }

    private func store(_ ledger: Ledger) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try JSONEncoder().encode(ledger).write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
        cached = ledger
    }
}
