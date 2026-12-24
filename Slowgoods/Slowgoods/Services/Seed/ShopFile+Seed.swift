import Foundation

extension ShopFile {
    /// What a first launch finds: a couple of things in the bag, a few saved, one order on its way
    /// and two that arrived. Ship with `ShopFile()` instead and the app starts empty.
    static func seeded(now: Date = Date(), calendar: Calendar = .current) -> ShopFile {
        let catalogue = Catalogue.seed
        let home = Address(name: "Ines Haverkamp", email: "ines@example.com", street: "Wilgenkade 18", postcode: "3512 KP", town: "Utrecht")

        func line(_ product: String, _ variant: String, _ quantity: Int, price: Money? = nil) -> Order.Line? {
            guard let item = catalogue.product(product), let finish = item.variant(variant) else { return nil }
            return Order.Line(key: ItemKey(productID: product, variantID: variant), name: item.name, variantName: finish.name,
                              form: item.form, colours: finish.colours, price: price ?? item.price, quantity: quantity)
        }
        func order(_ number: Int, _ daysAgo: Int, hour: Int, _ method: DeliveryMethod, _ lines: [Order.Line?], code: String? = nil) -> Order {
            let lines = lines.compactMap { $0 }
            let day = calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
            let placed = min(calendar.date(bySettingHour: hour, minute: 24, second: 0, of: day) ?? day, now)
            let totals = Pricing.standard.totals(lines: lines.map { ($0.price, $0.quantity) }, delivery: method, code: code)
            return Order(id: UUID(), number: number, placedAt: placed, lines: lines, totals: totals, delivery: method,
                         address: home, paymentReference: "DEMO-\(number)")
        }

        var file = ShopFile()
        file.bag = Bag(lines: [.init(key: ItemKey(productID: "morning", variantID: "celadon"), quantity: 2),
                               .init(key: ItemKey(productID: "suds", variantID: "oak"), quantity: 1)])
        file.saved = [("patience", "chalk", 2), ("milking", "walnut", 9), ("morning", "midnight", 16), ("toadstool", "brass", 30)].map { product, variant, days in
            SavedItem(key: ItemKey(productID: product, variantID: variant), savedAt: calendar.date(byAdding: .day, value: -days, to: now) ?? now)
        }
        file.searches = ["linen", "mug", "smoke glass"]
        file.orders = [
            order(1187, 4, hour: 9, .standard, [line("dairy", "chalk", 1), line("supper", "iron", 2)]),
            order(1142, 38, hour: 20, .standard, [line("suds", "walnut", 2), line("water", "smoke", 1)], code: "SLOWLY"),
            order(1069, 131, hour: 13, .collect, [line("hill", "charcoal", 1, price: Money(major: 178))])
        ]
        file.address = home
        file.nextNumber = 1203
        return file
    }
}
