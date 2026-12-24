import Foundation
import Testing
@testable import Vellum

@Suite("Journal on disk")
struct RepositoryTests {
    @Test("Entries and drafts survive a relaunch")
    func roundTrip() async throws {
        let folder = scratchFolder()
        let page = entry("Zoë’s café 👨‍👩‍👧‍👦", .bright, tags: ["food"], at: "2026-01-03T23:30:00Z", zone: lisbon)
        let draft = Draft(text: "half a tho", mood: .clear, tags: ["x"], prompt: "Why?")
        let first = FileJournalRepository(directory: folder)
        try await first.save(page)
        try await first.saveDraft(draft, for: .newPage)

        let relaunched = FileJournalRepository(directory: folder)
        #expect(try await relaunched.entries() == [page])
        #expect(try await relaunched.draft(for: .newPage) == draft)
        #expect(try await relaunched.draft(for: .entry(page.id)) == nil)
    }

    @Test("Sample pages appear once, and stay deleted when deleted")
    func seedsOnce() async throws {
        let folder = scratchFolder()
        let samples = SeedJournal.entries(clock: noon)
        let first = FileJournalRepository(directory: folder) { samples }
        let original = try await first.entries()
        #expect(original.count == samples.count && samples.count > 40)
        for page in original { try await first.delete(id: page.id) }

        let relaunched = FileJournalRepository(directory: folder) { samples }
        #expect(try await relaunched.entries().isEmpty)
    }

    @Test("A damaged file is reported and left exactly as it was")
    func damaged() async throws {
        let folder = scratchFolder()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "journal.json")
        let damage = Data("{\"version\":1,\"entr".utf8)
        try damage.write(to: file)

        let repository = FileJournalRepository(directory: folder)
        await #expect(throws: JournalFailure.unreadable) { try await repository.entries() }
        await #expect(throws: JournalFailure.unreadable) { try await repository.save(entry()) }
        #expect(try Data(contentsOf: file) == damage)
    }

    @Test("A write that fails changes nothing in memory either")
    func unwritable() async throws {
        let folder = scratchFolder()
        let repository = FileJournalRepository(directory: folder)
        let kept = entry("kept")
        try await repository.save(kept)
        // Swap the folder for a file, so the next write has nowhere to go.
        try FileManager.default.removeItem(at: folder)
        try Data().write(to: folder)
        await #expect(throws: JournalFailure.unwritable) { try await repository.save(entry("lost")) }
        #expect(try await repository.entries() == [kept])
    }

    @Test("Deleting something that isn't there says so")
    func missing() async {
        let repository = FileJournalRepository(directory: scratchFolder())
        await #expect(throws: JournalFailure.missing) { try await repository.delete(id: UUID()) }
    }

    @Test("Listeners hear about entries and drafts separately")
    func changes() async throws {
        let repository = FileJournalRepository(directory: scratchFolder())
        var heard = await repository.changes().makeAsyncIterator()
        try await repository.saveDraft(Draft(text: "a"), for: .newPage)
        try await repository.save(entry())
        #expect(await heard.next() == .drafts)
        #expect(await heard.next() == .entries)
    }

    @Test("Sample pages are never dated in the future")
    func seedDates() {
        for hour in ["00:05", "07:00", "23:55"] {
            let now = moment("2026-03-31T\(hour):00Z")
            let seeds = SeedJournal.entries(clock: .fixed(now))
            #expect(seeds.allSatisfy { $0.createdAt < now })
            #expect(Echo.find(on: LocalDay(now, in: .gmt), in: seeds) != nil)
        }
    }
}
