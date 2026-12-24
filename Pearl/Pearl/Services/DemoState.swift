#if DEBUG
import Foundation

/// The state a preview or a launch argument asks to see.
enum DemoState: String, CaseIterable, Sendable {
    case loading, empty, loaded, failed

    static let day = Day(2026, 5, 24)

    func repository(today: Day = day, scenario: SeedLedger.Scenario = .steady) -> any LedgerRepository {
        switch self {
        case .loading: MockLedgerRepository(.blank(), behaviour: .stalled)
        case .empty: MockLedgerRepository(.blank())
        case .loaded: MockLedgerRepository(SeedLedger.make(today: today, scenario: scenario))
        // Fails once, so Retry can be seen to work.
        case .failed: MockLedgerRepository(
            SeedLedger.make(today: today, scenario: scenario), behaviour: .failing(.unavailable, times: 1)
        )
        }
    }
}
#endif
