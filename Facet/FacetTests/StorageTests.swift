@testable import Facet
import Foundation
import Testing

struct StorageTests {
    @Test func whatIsSavedIsThereAfterARelaunch() async throws {
        let url = Bench.temporaryFile(), first = FileLibraryRepository(url: url) { Bench.samples }
        try await first.update { library in
            library.settings.newPerDay = 4
            library.decks[0].name = "Verbs"
            library.decks[0].mode = .type
            _ = try library.removeCard(library.decks[1].cards[0].id, from: library.decks[1].id)
        }
        let second = FileLibraryRepository(url: url) { Issue.record("A file that exists is not seeded again"); return Library() }
        #expect(try await second.library() == first.library())
        #expect(try await second.library().decks[0].mode == .type)
    }

    @Test func theSamplesAreWrittenOnce() async throws {
        let url = Bench.temporaryFile()
        _ = try await FileLibraryRepository(url: url) { Bench.samples }.library()
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test func aChangeThatFailsLeavesNoTrace() async throws {
        let repository = FileLibraryRepository(url: Bench.temporaryFile()) { Bench.samples }
        await #expect(throws: RepositoryError.deckMissing) {
            try await repository.update { library in
                library.settings.newPerDay = 50
                _ = try library.removeDeck(UUID())
            }
        }
        #expect(try await repository.library() == Bench.samples)
    }

    @Test func everyListenerHearsAboutAChange() async throws {
        let repository = Bench.repository()
        var (a, b) = (await repository.changes().makeAsyncIterator(), await repository.changes().makeAsyncIterator())
        try await repository.update { $0.settings.newPerDay = 2 }
        #expect(await a.next() != nil)
        #expect(await b.next() != nil)
    }
}
