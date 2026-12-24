import Foundation

/// Wraps any repository and makes it misbehave, for previews, tests and launch arguments.
actor ScenarioRepository: ShopRepository {
    enum Scenario: Sendable, Hashable {
        case normal
        /// Answers after a pause.
        case slow(Duration)
        /// Never answers, which holds a screen on its skeleton.
        case stalled
        /// Answers that there is nothing.
        case empty
        /// Fails every time, until told to become something else.
        case failing(ShopFault)
        /// Fails until this long after the first request, so Retry can be seen working by hand.
        case outage(Duration, ShopFault)
    }

    private let base: any ShopRepository
    private var scenario: Scenario
    private var outageBegan: ContinuousClock.Instant?

    init(_ base: any ShopRepository, scenario: Scenario) {
        self.base = base
        self.scenario = scenario
    }

    func become(_ scenario: Scenario) {
        self.scenario = scenario
        outageBegan = nil
    }

    /// Returns true when the caller should answer with nothing.
    private func gate() async throws -> Bool {
        switch scenario {
        case .normal:
            return false
        case .slow(let pause):
            try await Task.sleep(for: pause)
            return false
        case .stalled:
            try await Task.sleep(for: .seconds(86_400))
            return false
        case .empty:
            return true
        case .failing(let fault):
            throw fault
        case .outage(let length, let fault):
            let began = outageBegan ?? .now
            outageBegan = began
            if began.duration(to: .now) < length { throw fault }
            return false
        }
    }

    func catalogue() async throws -> Catalogue { try await gate() ? .empty : await base.catalogue() }
    func bag() async throws -> Bag { try await gate() ? .empty : await base.bag() }
    func savedItems() async throws -> [SavedItem] { try await gate() ? [] : await base.savedItems() }
    func searches() async throws -> [String] { try await gate() ? [] : await base.searches() }
    func orders() async throws -> [Order] { try await gate() ? [] : await base.orders() }
    func address() async throws -> Address? { try await gate() ? nil : await base.address() }

    func order(placedBy attempt: UUID) async throws -> Order? { try await gate() ? nil : await base.order(placedBy: attempt) }

    func save(_ bag: Bag) async throws {
        _ = try await gate()
        try await base.save(bag)
    }

    func save(searches: [String]) async throws {
        _ = try await gate()
        try await base.save(searches: searches)
    }

    func setSaved(_ isSaved: Bool, _ key: ItemKey) async throws {
        _ = try await gate()
        try await base.setSaved(isSaved, key)
    }

    func place(_ draft: OrderDraft) async throws -> Order {
        _ = try await gate()
        return try await base.place(draft)
    }
}
