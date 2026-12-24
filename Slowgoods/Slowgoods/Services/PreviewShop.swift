import Foundation

/// A stocked, in-memory shop for previews and tests.
enum PreviewShop {
    static func repository(_ scenario: ScenarioRepository.Scenario = .normal) -> any ShopRepository {
        ScenarioRepository(LocalShopRepository(storage: .memory, firstLaunch: .seeded()), scenario: scenario)
    }

    @MainActor
    static func bag(_ repository: any ShopRepository) -> BagViewModel { BagViewModel(repository: repository) }

    /// Scenario for each of the four states, in the order the previews show them.
    static let loading = ScenarioRepository.Scenario.stalled
    static let empty = ScenarioRepository.Scenario.empty
    static let loaded = ScenarioRepository.Scenario.normal
    static let failed = ScenarioRepository.Scenario.failing(.offline)
}
