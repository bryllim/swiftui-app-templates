import Foundation
import Testing
@testable import Slowgoods

struct RepositoryTests {
    @Test func everythingSurvivesARelaunch() async throws {
        let url = TestShop.temporaryURL()
        let first = TestShop.repository(TestShop.bag((TestShop.cup, 1)), storage: .file(url))
        try await first.setSaved(true, TestShop.pot)
        let order = try await first.place(OrderDraft(attempt: UUID(), bag: TestShop.bag((TestShop.pot, 2)), address: TestShop.address, paymentReference: "R"))
        var bag = TestShop.bag((TestShop.cup, 3))
        bag.code = "SLOWLY"
        bag.delivery = .collect
        try await first.save(bag)

        let second = TestShop.repository(storage: .file(url))
        #expect(try await second.bag() == bag)
        #expect(try await second.savedItems().map(\.key) == [TestShop.pot])
        #expect(try await second.orders() == [order])
        #expect(try await second.address() == TestShop.address)
        #expect(try await second.catalogue().stock(of: TestShop.pot) == 1)
    }

    @Test func theFirstLaunchDatasetIsWrittenOnlyOnce() async throws {
        let url = TestShop.temporaryURL()
        let first = TestShop.repository(TestShop.bag((TestShop.cup, 2)), storage: .file(url))
        #expect(try await first.bag().count == 2)
        try await first.save(Bag())
        let second = TestShop.repository(TestShop.bag((TestShop.cup, 2)), storage: .file(url))
        #expect(try await second.bag().lines.isEmpty)
    }

    @Test func aFileFromBeforeSearchesWereKeptStillOpens() async throws {
        let url = TestShop.temporaryURL()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"version":1,"nextNumber":1500}"#.utf8).write(to: url)
        let repository = TestShop.repository(storage: .file(url))
        #expect(try await repository.searches().isEmpty)
        try await repository.save(searches: ["mug"])
        #expect(try await repository.searches() == ["mug"])
        #expect(!FileManager.default.fileExists(atPath: url.deletingPathExtension().appendingPathExtension("damaged.json").path))
    }

    @Test func aDamagedFileIsSetAsideNotDeleted() async throws {
        let url = TestShop.temporaryURL()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        let repository = TestShop.repository(TestShop.bag((TestShop.cup, 1)), storage: .file(url))
        #expect(try await repository.bag().lines.isEmpty)
        let aside = url.deletingPathExtension().appendingPathExtension("damaged.json")
        #expect(try Data(contentsOf: aside) == Data("not json".utf8))
    }

    @Test func aFailedWriteReportsAndKeepsTheOldValue() async throws {
        // A folder where the file should be cannot be written over.
        let url = TestShop.temporaryURL()
        let repository = TestShop.repository(TestShop.bag((TestShop.cup, 1)), storage: .file(url))
        #expect(try await repository.bag().count == 1)
        try FileManager.default.removeItem(at: url)
        try FileManager.default.createDirectory(at: url.appending(path: "blocker"), withIntermediateDirectories: true)
        await #expect(throws: ShopFault.storage) { try await repository.save(Bag()) }
        #expect(try await repository.bag().count == 1)
    }

    @Test func theSameAttemptReturnsTheSameOrder() async throws {
        let repository = TestShop.repository()
        let draft = OrderDraft(attempt: UUID(), bag: TestShop.bag((TestShop.pot, 1)), address: TestShop.address, paymentReference: "R")
        async let a = repository.place(draft)
        async let b = repository.place(draft)
        let (first, second) = try await (a, b)
        #expect(first == second)
        #expect(try await repository.catalogue().stock(of: TestShop.pot) == 2)
    }

    @Test func aShortLineStopsTheWholeOrder() async throws {
        let repository = TestShop.repository(potStock: 1)
        let draft = OrderDraft(attempt: UUID(), bag: TestShop.bag((TestShop.cup, 1), (TestShop.pot, 2)), address: TestShop.address, paymentReference: "R")
        await #expect(throws: ShopFault.soldOut(["Pot"])) { try await repository.place(draft) }
        #expect(try await repository.catalogue().stock(of: TestShop.cup) == 10)
        await #expect(throws: ShopFault.emptyBag) {
            try await repository.place(OrderDraft(attempt: UUID(), bag: Bag(), address: TestShop.address, paymentReference: "R"))
        }
    }

    @Test func savingTwiceKeepsOneEntry() async throws {
        let repository = TestShop.repository()
        try await repository.setSaved(true, TestShop.pot)
        try await repository.setSaved(true, TestShop.potGreen)
        #expect(try await repository.savedItems().map(\.key) == [TestShop.potGreen])
        try await repository.setSaved(false, TestShop.pot)
        #expect(try await repository.savedItems().isEmpty)
    }
}
