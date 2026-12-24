import Foundation
import Observation

@MainActor
@Observable
final class SearchViewModel {
    /// Empty means the search ran and found nothing.
    private(set) var state: LoadState<[Product]> = .loading
    var filter: ShopFilter { didSet { if filter != oldValue { refresh() } } }
    var showsFilters = false
    /// What was looked for lately, newest first.
    private(set) var recent: [String] = []
    private static let mostRecent = 4
    private var products: [Product] = []
    private var saving: Task<Void, Never>?
    private let repository: any ShopRepository

    init(repository: any ShopRepository, filter: ShopFilter = ShopFilter()) {
        self.repository = repository
        self.filter = filter
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let (catalogue, searches) = try await (repository.catalogue(), repository.searches())
            (products, recent) = (catalogue.products, searches)
            show()
        } catch {
            state = .failed(ShopFault(error))
        }
    }

    /// Typing while the catalogue is still on its way must not flash "nothing found".
    private func refresh() {
        guard !state.isLoading, state.fault == nil else { return }
        show()
    }

    private func show() {
        let found = filter.apply(to: products)
        state = found.isEmpty ? .empty : .loaded(found)
    }

    func toggle(_ category: Category) { filter.categories.formSymmetricDifference([category]) }
    func toggle(_ finish: Finish) { filter.finishes.formSymmetricDifference([finish]) }
    func toggle(ceiling: Money) { filter.ceiling = filter.ceiling == ceiling ? nil : ceiling }

    func startOver() { filter = ShopFilter() }

    // MARK: Recent searches

    private var typed: String { filter.text.trimmingCharacters(in: .whitespaces) }

    /// Nothing has been asked for yet, so there is room to offer what was asked for before.
    var isIdle: Bool { typed.isEmpty && !filter.isActive }

    /// Keeps what is typed. Called when someone presses Search or opens a result, not at every letter.
    /// Words that found nothing are not worth offering again.
    func remember() {
        let words = typed
        guard !words.isEmpty, state.value != nil else { return }
        keep([words] + recent.filter { $0.caseInsensitiveCompare(words) != .orderedSame })
    }

    func repeatSearch(_ words: String) { filter.text = words }
    func forget(_ words: String) { keep(recent.filter { $0 != words }) }

    private func keep(_ searches: [String]) {
        recent = Array(searches.prefix(Self.mostRecent))
        // Losing one of these to a failed write is not worth stopping anyone for.
        saving = Task { [saving, recent, repository] in
            await saving?.value
            try? await repository.save(searches: recent)
        }
    }

    func settled() async { await saving?.value }
}
