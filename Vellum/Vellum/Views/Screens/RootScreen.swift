import SwiftUI

/// The light, the two places in it, whatever is open over them, and the undo notice.
struct RootScreen: View {
    private let journal: Journal
    private let options: LaunchOptions

    @State private var root: RootViewModel
    @State private var pages: PagesViewModel
    @State private var patterns: PatternsViewModel
    /// Kept here so a search is still there after reading something it found.
    @State private var search: SearchViewModel
    @State private var blend = MoodBlend(.clear)
    @State private var presence = 0.6
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(journal: Journal, options: LaunchOptions = LaunchOptions()) {
        self.journal = journal
        self.options = options
        let root = RootViewModel(repository: journal.repository, place: options.place)
        root.overlay = options.overlay
        _root = State(initialValue: root)
        _pages = State(initialValue: PagesViewModel(
            repository: journal.repository, clock: journal.clock, memory: journal.promptMemory
        ))
        _search = State(initialValue: SearchViewModel(repository: journal.repository, clock: journal.clock))
        _patterns = State(initialValue: PatternsViewModel(repository: journal.repository, clock: journal.clock))
    }

    var body: some View {
        ZStack {
            places.environment(\.isCovered, root.overlay != nil)
            if let overlay = root.overlay {
                screen(for: overlay)
                    .id(overlay)
                    .transition(reduceMotion ? .opacity : .opening(from: root.origin))
                    .zIndex(1)
            }
        }
        .animation(Motion.calmed(Motion.settle, reduceMotion), value: root.overlay)
        .task { await pages.follow() }
        .task(id: root.freshEntry) {
            guard root.freshEntry != nil, (try? await Task.sleep(for: .seconds(2.4))) != nil else { return }
            root.freshEntrySettled()
        }
        .task { await patterns.follow() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { catchUp() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in catchUp() }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: RunLoop.main)) { _ in catchUp() }
    }

    private var places: some View {
        ZStack(alignment: .bottom) {
            AuraView(blend: blend, presence: presence)
            ZStack {
                switch root.place {
                case .pages: PagesScreen(model: pages, root: root, startsOnMonths: options.isMonth, light: shine).transition(.haze)
                case .patterns: PatternsScreen(model: patterns, light: shine, startOver: root.askToStartOver).transition(.haze)
                }
            }
            VStack(spacing: Space.small) {
                if let notice = root.notice {
                    UndoNotice(message: notice, undo: root.removed == nil ? nil : { Task { await root.undo() } })
                        .transition(.haze)
                }
                WritingBar(place: $root.place, blend: blend) { root.write(prompt: pages.prompt) }
            }
            .animation(Motion.calmed(Motion.settle, reduceMotion), value: root.notice)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .hiddenFromVoiceOver(root.overlay != nil)
        .onChange(of: root.notice) { _, notice in
            if let notice { AccessibilityNotification.Announcement(notice).post() }
        }
    }

    private func shine(_ blend: MoodBlend, _ presence: Double) {
        self.blend = blend
        self.presence = presence
    }

    @ViewBuilder
    private func screen(for overlay: Overlay) -> some View {
        switch overlay {
        case .compose(let target, let prompt):
            ComposeScreen(
                model: ComposeViewModel(target: target, prompt: prompt, repository: journal.repository, clock: journal.clock),
                root: root, tray: options.tray
            )
        case .reader(let scope):
            ReaderScreen(model: ReaderViewModel(scope: scope, repository: journal.repository, clock: journal.clock), root: root)
        case .search:
            SearchScreen(model: search, root: root)
        case .startOver:
            StartOverScreen(startOver: pages.startOver, close: root.closeOverlay)
        }
    }

    /// The phone may have crossed midnight, or a border, since we last looked.
    private func catchUp() {
        Task {
            await pages.refresh()
            await patterns.refresh()
        }
    }
}

#Preview("Populated") { RootScreen(journal: .sample(PreviewJournal.repository())) }
#Preview("Empty") { RootScreen(journal: .sample(PreviewJournal.empty())) }
#Preview("Loading") { RootScreen(journal: .sample(PreviewJournal.repository(.stalled))) }
#Preview("Error") { RootScreen(journal: .sample(PreviewJournal.repository(.failingReads(1)))) }
