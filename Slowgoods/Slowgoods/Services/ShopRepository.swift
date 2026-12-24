import Foundation

/// Everything the app needs from the outside world. Swap the implementation, keep the app.
protocol ShopRepository: Sendable {
    /// The catalogue, with stock as it is right now.
    func catalogue() async throws -> Catalogue
    func bag() async throws -> Bag
    func save(_ bag: Bag) async throws
    func savedItems() async throws -> [SavedItem]
    func setSaved(_ isSaved: Bool, _ key: ItemKey) async throws
    /// What was looked for lately, newest first.
    func searches() async throws -> [String]
    func save(searches: [String]) async throws
    /// Newest first.
    func orders() async throws -> [Order]
    func address() async throws -> Address?
    /// Files the order, takes the stock and empties the bag. Calling again with the same
    /// `attempt` must return the first order and change nothing.
    func place(_ draft: OrderDraft) async throws -> Order
    /// The order filed under an attempt, or nil if none was. Asked when a reply was lost and the customer
    /// has since changed something.
    func order(placedBy attempt: UUID) async throws -> Order?
}

/// Everything the customer has done, as one versioned document.
struct ShopFile: Codable, Sendable, Hashable {
    var version = 1
    var bag = Bag()
    var saved: [SavedItem] = []
    var searches: [String] = []
    var orders: [Order] = []
    var address: Address?
    /// Units sold on this device, by `ItemKey.id`. Taken off the catalogue's stock.
    var sold: [String: Int] = [:]
    /// Which checkout attempt produced which order.
    var attempts: [UUID: UUID] = [:]
    var nextNumber = 1001
}

extension ShopFile {
    /// Written out so that a file from before a property was added still opens, with that property at its default.
    init(from decoder: any Decoder) throws {
        let file = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        version = try file.decodeIfPresent(Int.self, forKey: .version) ?? version
        bag = try file.decodeIfPresent(Bag.self, forKey: .bag) ?? bag
        saved = try file.decodeIfPresent([SavedItem].self, forKey: .saved) ?? saved
        searches = try file.decodeIfPresent([String].self, forKey: .searches) ?? searches
        orders = try file.decodeIfPresent([Order].self, forKey: .orders) ?? orders
        address = try file.decodeIfPresent(Address.self, forKey: .address)
        sold = try file.decodeIfPresent([String: Int].self, forKey: .sold) ?? sold
        attempts = try file.decodeIfPresent([UUID: UUID].self, forKey: .attempts) ?? attempts
        nextNumber = try file.decodeIfPresent(Int.self, forKey: .nextNumber) ?? nextNumber
    }
}

/// The local-first shop: a bundled catalogue and one JSON file. Being an actor, it handles one
/// request at a time, which is what makes `place` safe to call twice at once.
actor LocalShopRepository: ShopRepository {
    enum Storage: Sendable {
        case file(URL)
        /// For previews and tests.
        case memory
    }

    private let storage: Storage
    private let stocked: Catalogue
    private let pricing: Pricing
    private let firstLaunch: ShopFile
    private let now: @Sendable () -> Date
    private var cached: ShopFile?

    init(storage: Storage, catalogue: Catalogue = .seed, pricing: Pricing = .standard,
         firstLaunch: ShopFile = ShopFile(), now: @escaping @Sendable () -> Date = { Date() }) {
        self.storage = storage
        self.stocked = catalogue
        self.pricing = pricing
        self.firstLaunch = firstLaunch
        self.now = now
    }

    /// Application Support, which is backed up but not shown to the customer.
    static func defaultURL() -> URL {
        URL.applicationSupportDirectory.appending(path: "Slowgoods/store.json")
    }

    // MARK: Reading

    func catalogue() throws -> Catalogue {
        let file = try load()
        var catalogue = stocked
        for p in catalogue.products.indices {
            for v in catalogue.products[p].variants.indices {
                let key = ItemKey(productID: catalogue.products[p].id, variantID: catalogue.products[p].variants[v].id)
                catalogue.products[p].variants[v].stock -= file.sold[key.id] ?? 0
            }
        }
        return catalogue
    }

    func bag() throws -> Bag { try load().bag }
    func savedItems() throws -> [SavedItem] { try load().saved.sorted { $0.savedAt > $1.savedAt } }
    func searches() throws -> [String] { try load().searches }
    func orders() throws -> [Order] { try load().orders.sorted { $0.placedAt > $1.placedAt } }
    func address() throws -> Address? { try load().address }

    // MARK: Writing

    func save(_ bag: Bag) throws { try update { $0.bag = bag } }
    func save(searches: [String]) throws { try update { $0.searches = searches } }

    func setSaved(_ isSaved: Bool, _ key: ItemKey) throws {
        let date = now()
        try update { file in
            file.saved.removeAll { $0.id == key.productID }
            if isSaved { file.saved.append(SavedItem(key: key, savedAt: date)) }
        }
    }

    func order(placedBy attempt: UUID) throws -> Order? {
        let file = try load()
        return file.attempts[attempt].flatMap { id in file.orders.first { $0.id == id } }
    }

    func place(_ draft: OrderDraft) throws -> Order {
        if let order = try order(placedBy: draft.attempt) { return order }
        let file = try load()
        guard !draft.bag.lines.isEmpty else { throw ShopFault.emptyBag }

        // Stock may have moved since the bag was filled. Check every line before taking any.
        let catalogue = try catalogue()
        var lines: [Order.Line] = []
        var short: [String] = []
        for line in draft.bag.lines {
            guard let product = catalogue.product(line.key.productID), let variant = product.variant(line.key.variantID),
                  variant.stock >= line.quantity else {
                short.append(catalogue.product(line.key.productID)?.name ?? "Something in your bag")
                continue
            }
            lines.append(Order.Line(key: line.key, name: product.name, variantName: variant.name, form: product.form,
                                    colours: variant.colours, price: product.price, quantity: line.quantity))
        }
        guard short.isEmpty else { throw ShopFault.soldOut(short) }

        let totals = pricing.totals(lines: lines.map { ($0.price, $0.quantity) }, delivery: draft.bag.delivery, code: draft.bag.code)
        let order = Order(id: UUID(), number: file.nextNumber, placedAt: now(), lines: lines, totals: totals,
                          delivery: draft.bag.delivery, address: draft.address, paymentReference: draft.paymentReference)
        try update { file in
            file.orders.append(order)
            file.attempts[draft.attempt] = order.id
            file.nextNumber += 1
            file.address = draft.address
            file.bag = Bag()
            for line in lines { file.sold[line.key.id, default: 0] += line.quantity }
        }
        return order
    }

    // MARK: The file

    private func load() throws -> ShopFile {
        if let cached { return cached }
        guard case .file(let url) = storage, FileManager.default.fileExists(atPath: url.path) else {
            try write(firstLaunch)
            return firstLaunch
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw ShopFault.storage
        }
        do {
            let file = try JSONDecoder().decode(ShopFile.self, from: data)
            cached = file
            return file
        } catch {
            // Damaged beyond reading. Set it aside for support to look at, and open an empty shop.
            let aside = url.deletingPathExtension().appendingPathExtension("damaged.json")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.moveItem(at: url, to: aside)
            let fresh = ShopFile()
            try write(fresh)
            return fresh
        }
    }

    /// Applies a change to a copy and keeps it only once it is safely on disk.
    private func update(_ change: (inout ShopFile) -> Void) throws {
        var file = try load()
        change(&file)
        try write(file)
    }

    private func write(_ file: ShopFile) throws {
        if case .file(let url) = storage {
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(file).write(to: url, options: .atomic)
            } catch {
                throw ShopFault.storage
            }
        }
        cached = file
    }
}
