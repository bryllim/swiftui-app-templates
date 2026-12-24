import Foundation
import Observation

/// The bag. One of these lives as long as the app, because the tab bar, the product page
/// and the bag itself all need to agree on what is in it.
@MainActor
@Observable
final class BagViewModel {
    private(set) var state: LoadState<BagContents> = .loading
    /// Quantities the shop had to lower since last time, in words.
    private(set) var adjustments: [String] = []
    /// The line just taken out, kept so it can be put back.
    private(set) var removed: (line: BagContents.Line, index: Int)?
    /// Set when a change could not be saved. The bag on screen has already been put back.
    private(set) var saveFault: ShopFault?

    private let repository: any ShopRepository
    private let pricing: Pricing
    private var bag = Bag()
    private var catalogue = Catalogue.empty
    private var isReady = false
    /// Saves run one after another in the order they were asked for.
    private var saving: Task<Void, Never>?

    init(repository: any ShopRepository, pricing: Pricing = .standard) {
        self.repository = repository
        self.pricing = pricing
    }

    /// Nil until the bag has loaded, and when it could not be. That is not the same as empty.
    var count: Int? {
        switch state {
        case .loaded(let contents): contents.lines.reduce(0) { $0 + $1.quantity }
        case .empty: 0
        case .loading, .failed: nil
        }
    }

    // MARK: Loading

    func load() async {
        if state.value == nil { state = .loading }
        // Read after any change still being written, or the bag would jump back to how it was.
        await settled()
        let before = bag
        do {
            let (catalogue, stored) = try await (repository.catalogue(), repository.bag())
            self.catalogue = catalogue
            // Something changed while this was loading. What is on screen is newer than what was read.
            if bag == before { bag = stored }
            isReady = true
            let changes = bag.reconcile { catalogue.stock(of: $0) }
            adjustments = changes.map(describe)
            show()
            if !changes.isEmpty { save(insteadOf: stored) }
        } catch {
            isReady = false
            state = .failed(ShopFault(error))
        }
    }

    private func describe(_ change: Bag.Adjustment) -> String {
        let name = catalogue.product(change.key.productID)?.name ?? "One item"
        return change.to == 0
            ? "\(name) sold out while you were away, so it has left the bag."
            : "Only \(change.to) of \(name) left. You had \(change.from)."
    }

    private func show() {
        let contents = BagContents(bag, catalogue: catalogue, pricing: pricing)
        state = contents.lines.isEmpty ? .empty : .loaded(contents)
    }

    /// Saves behind the change already on screen. If saving fails, the change is undone.
    private func save(insteadOf previous: Bag) {
        let wanted = bag
        saving = Task { [saving, repository] in
            await saving?.value
            do {
                try await repository.save(wanted)
                saveFault = nil
            } catch {
                saveFault = ShopFault(error)
                // Something newer may have been chosen while this was failing. Leave that alone.
                if bag == wanted {
                    bag = previous
                    show()
                }
            }
        }
    }

    /// Returns once everything asked for so far has been saved, or has failed to.
    func settled() async { await saving?.value }

    private func change(_ edit: (inout Bag) -> Void) {
        let previous = bag
        edit(&bag)
        guard bag != previous else { return }
        show()
        save(insteadOf: previous)
    }

    // MARK: Changing

    /// Loads the bag first if it has to. Nil when it could not be reached.
    func add(_ key: ItemKey) async -> Bag.AddResult? {
        if !isReady { await load() }
        return addNow(key)
    }

    /// Answers in the same frame, so the page can too, and saves in its own time. Nil when the bag has not loaded.
    func addNow(_ key: ItemKey) -> Bag.AddResult? {
        guard isReady else { return nil }
        var result = Bag.AddResult.soldOut
        change { result = $0.add(key, stock: catalogue.stock(of: key)) }
        return result
    }

    func quantity(of key: ItemKey) -> Int {
        state.value?.lines.first { $0.key == key }?.quantity ?? 0
    }

    func setQuantity(_ quantity: Int, of line: BagContents.Line) {
        if quantity <= 0 { return remove(line) }
        removed = nil
        change { $0.setQuantity(quantity, of: line.key, stock: line.variant.stock) }
    }

    func remove(_ line: BagContents.Line) {
        guard let index = bag.lines.firstIndex(where: { $0.key == line.key }) else { return }
        removed = (line, index)
        change { $0.lines.remove(at: index) }
    }

    func undoRemove() {
        guard let removed else { return }
        self.removed = nil
        change { bag in
            guard bag.quantity(of: removed.line.key) == 0 else { return }
            bag.lines.insert(.init(key: removed.line.key, quantity: removed.line.quantity), at: min(removed.index, bag.lines.count))
        }
    }

    func dismissUndo() { removed = nil }
    func dismissAdjustments() { adjustments = [] }
    func dismissSaveFault() { saveFault = nil }

    func apply(code: String) {
        let typed = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        change { $0.code = typed.isEmpty ? nil : typed }
    }
}
