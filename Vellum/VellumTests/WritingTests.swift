import Foundation
import Testing
@testable import Vellum

@MainActor
@Suite("Writing, keeping and undoing")
struct WritingTests {
    private func compose(_ repository: any JournalRepository, _ target: DraftTarget = .newPage) -> ComposeViewModel {
        ComposeViewModel(target: target, prompt: "Why?", repository: repository, clock: noon)
    }

    @Test("Blank, then written, then kept as an entry under the same id")
    func keep() async throws {
        let repository = MockJournalRepository()
        let model = compose(repository)
        #expect(model.state.isLoading)
        await model.load()
        #expect(model.state == .empty && model.nextStep == .write)
        model.write("  A small thing  ")
        #expect(model.nextStep == .chooseMood)
        model.choose(.clear)
        model.addTag("#Garden")
        #expect(model.nextStep == .keep)
        let previewed = model.draft.id
        let kept = try #require(await model.keep())
        #expect(kept.id == previewed)
        // A straggling autocorrection must not resurrect the draft.
        model.write("A small thing!")
        await model.settle()
        #expect(kept.text == "A small thing" && kept.tags == ["garden"] && kept.prompt == "Why?")
        #expect(kept.day == LocalDay(year: 2026, month: 3, day: 10))
        #expect(try await repository.entries() == [kept])
        #expect(try await repository.draft(for: .newPage) == nil)
    }

    @Test("Everything typed is on disk without leaving the screen, and comes back after a relaunch")
    func draftSurvives() async {
        let folder = scratchFolder()
        let model = compose(FileJournalRepository(directory: folder))
        await model.load()
        for length in 1...40 { model.write(String(repeating: "a", count: length)) }
        model.choose(.low)
        await model.settle()

        let relaunched = compose(FileJournalRepository(directory: folder))
        await relaunched.load()
        #expect(relaunched.draft.text.count == 40 && relaunched.draft.mood == .low)
        #expect(relaunched.draft == model.draft)
    }

    @Test("Too long can be written and is saved as a draft, but not kept")
    func overdrawn() async {
        let model = compose(MockJournalRepository())
        await model.load()
        model.write(String(repeating: "é", count: 281))
        model.choose(.calm)
        #expect(model.nextStep == .trim)
        #expect(await model.keep() == nil)
        model.write(String(repeating: "é", count: 280))
        #expect(model.nextStep == .keep)
    }

    @Test("If keeping fails the words stay, and a second go works")
    func keepFails() async {
        let repository = MockJournalRepository(behaviour: .failingWrites)
        let model = compose(repository)
        await model.load()
        model.write("Precious")
        model.choose(.low)
        #expect(await model.keep() == nil)
        #expect(model.keepFailure == .unwritable && model.draft.text == "Precious")
        await repository.behave(.normal)
        #expect(await model.keep()?.text == "Precious")
        #expect(model.keepFailure == nil)
    }

    @Test("Opening fails, then retries into the draft")
    func loadFails() async {
        let repository = MockJournalRepository(drafts: [.newPage: Draft(text: "still here")], behaviour: .failingReads(1))
        let model = compose(repository)
        await model.load()
        #expect(model.state.failure == .unreadable)
        model.write("must not overwrite")
        await model.load()
        #expect(model.state.value?.text == "still here")
    }

    @Test("Editing keeps the id, day and time, and marks the page as edited")
    func edit() async throws {
        let original = entry("Before", .calm, at: "2026-01-03T23:30:00Z", zone: lisbon)
        let repository = MockJournalRepository([original])
        let model = compose(repository, .entry(original.id))
        await model.load()
        #expect(model.draft.text == "Before" && !model.hasUnkeptChanges)
        model.write("After")
        let kept = try #require(await model.keep())
        #expect(kept.id == original.id && kept.day == original.day && kept.createdAt == original.createdAt)
        #expect(kept.text == "After" && kept.editedAt != nil)
        #expect(try await repository.entries().count == 1)
    }

    @Test("Looking without touching leaves no draft and no edit mark")
    func untouched() async throws {
        let original = entry("Same")
        let repository = MockJournalRepository([original])
        let model = compose(repository, .entry(original.id))
        await model.load()
        #expect(await model.keep() == original)
        await model.setAside()
        #expect(try await repository.draft(for: .entry(original.id)) == nil)
    }

    @Test("Editing a page that has gone says so")
    func editMissing() async {
        let model = compose(MockJournalRepository(), .entry(UUID()))
        await model.load()
        #expect(model.state.failure == .missing)
    }

    @Test("Delete, then undo, puts back the very same page")
    func undoDelete() async throws {
        let page = entry("Keep me")
        let repository = MockJournalRepository([page])
        let root = RootViewModel(repository: repository)
        root.read(.entry(page.id))
        await root.delete(page)
        #expect(root.overlay == nil && root.removed == .entry(page))
        #expect(try await repository.entries().isEmpty)
        await root.undo()
        #expect(try await repository.entries() == [page])
        #expect(root.removed == nil && root.notice == nil)
    }

    @Test("The offer to undo lapses")
    func undoLapses() async {
        let page = entry()
        let root = RootViewModel(repository: MockJournalRepository([page]), undoWindow: .milliseconds(30))
        await root.delete(page)
        #expect(await eventually { root.removed == nil && root.notice == nil })
    }

    @Test("A delete that fails keeps the page and explains")
    func deleteFails() async throws {
        let page = entry()
        let repository = MockJournalRepository([page], behaviour: .failingWrites)
        let root = RootViewModel(repository: repository)
        await root.delete(page)
        #expect(root.removed == nil && root.notice != nil)
        #expect(try await repository.entries() == [page])
    }

    @Test("A draft thrown away can be fetched back")
    func throwAway() async throws {
        let repository = MockJournalRepository()
        let model = compose(repository)
        await model.load()
        model.write("Oops")
        let thrown = try #require(await model.throwAway())
        #expect(try await repository.draft(for: .newPage) == nil)
        let root = RootViewModel(repository: repository)
        root.didThrowAway(thrown, target: .newPage)
        await root.undo()
        #expect(try await repository.draft(for: .newPage)?.text == "Oops")
    }
}
