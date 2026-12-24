import Foundation
@testable import Slowgoods

/// A calendar that does not depend on where the tests run.
enum TestCalendar {
    static func gregorian(_ zone: String = "Europe/Amsterdam") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_GB")
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0, in calendar: Calendar = gregorian()) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
}

/// A two-product shop with numbers that are easy to add up.
enum TestShop {
    static let pot = ItemKey(productID: "pot", variantID: "blue")
    static let potGreen = ItemKey(productID: "pot", variantID: "green")
    static let cup = ItemKey(productID: "cup", variantID: "white")
    static let address = Address(name: "Ada", email: "ada@example.com", street: "Hoogstraat 4", postcode: "1011 AB", town: "Delft")

    static func catalogue(potStock: Int = 3, cupStock: Int = 10) -> Catalogue {
        let maker = Maker(id: "maker", name: "Test Maker", place: "Nowhere", craft: "Potter")
        func product(_ id: String, _ price: Money, _ variants: [Variant]) -> Product {
            Product(id: id, name: id.capitalized, kind: "Thing", form: .mug, category: .table, maker: maker, price: price, note: "Note",
                    material: "Clay", care: "Wash it", size: Dimensions(width: 10, height: 10, depth: 10, weight: 100), batch: 20, variants: variants)
        }
        func variant(_ id: String, _ finish: Finish, _ stock: Int) -> Variant {
            Variant(id: id, name: id.capitalized, colours: Colourway(main: finish, accent: .chalk), stock: stock)
        }
        return Catalogue(products: [
            product("pot", Money(major: 40), [variant("blue", .midnight, potStock), variant("green", .celadon, 0)]),
            product("cup", Money(major: 12, 50), [variant("white", .chalk, cupStock)])
        ], lookbook: [])
    }

    static func repository(_ bag: Bag = Bag(), potStock: Int = 3, storage: LocalShopRepository.Storage = .memory) -> LocalShopRepository {
        var file = ShopFile()
        file.bag = bag
        return LocalShopRepository(storage: storage, catalogue: catalogue(potStock: potStock), firstLaunch: file)
    }

    static func bag(_ lines: (ItemKey, Int)...) -> Bag { Bag(lines: lines.map { Bag.Line(key: $0.0, quantity: $0.1) }) }

    static func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "slowgoods-tests/\(UUID().uuidString)/shop.json")
    }
}

/// Lets an awaited thing happen on the main actor without sleeping for a guessed time.
@MainActor
func eventually(_ condition: @MainActor () -> Bool) async -> Bool {
    for _ in 0..<400 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return condition()
}
