import SwiftUI

/// What is open below the writing in place of the keyboard.
enum ComposeTray: String { case mood, tags }

/// One page. Nothing on it but the writing, and the light, which turns to whatever mood it's given.
struct ComposeScreen: View {
    @State private var model: ComposeViewModel
    private let root: RootViewModel

    @State private var tray: ComposeTray?
    @State private var passing: MoodBlend?
    @FocusState private var isWriting: Bool
    @Shades private var shades
    @Environment(\.move) private var move
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: ComposeViewModel, root: RootViewModel, tray: ComposeTray? = nil) {
        _model = State(initialValue: model)
        _tray = State(initialValue: tray)
        self.root = root
    }

    /// Height of the row at the top.
    static let bar: CGFloat = 52

    private var blend: MoodBlend { passing ?? MoodBlend(model.draft.mood ?? .clear) }

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                buttons
                page(height: proxy.size.height)
            }
        }
        .background {
            AuraView(blend: blend, presence: model.state.failure == nil ? 1 : 0.35, isHeld: passing != nil)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, setAside)
        .task {
            await model.load()
            // Raising the keyboard while the page is still opening makes both of them stutter.
            try? await Task.sleep(for: .milliseconds(420))
            if tray == nil, model.state.failure == nil { isWriting = true }
        }
        .onChange(of: isWriting) { _, writing in if writing { move(Motion.settle) { tray = nil } } }
        .onChange(of: scenePhase) { _, phase in if phase != .active { Task { await model.settle() } } }
        .onDisappear { [model] in Task { await model.setAside() } }
    }

    @ViewBuilder
    private func page(height: CGFloat) -> some View {
        switch model.state {
        case .loading:
            PlaceholderLines([0.94, 0.82, 0.46], .page).padding(.horizontal, Space.margin).padding(.top, Space.regular)
            Spacer(minLength: 0)
        case .failed(let failure):
            ScrollView {
                StateMessage(poise: .dimmed, title: "This page won’t open", message: failure.explanation, actionTitle: "Try again") {
                    Task { await model.load() }
                }
                .padding(.top, Space.wide)
            }
        case .empty, .loaded:
            ComposePage(model: model, isWriting: $isWriting)
            ComposeTools(model: model, tray: tray, open: show)
            switch tray {
            case .mood:
                MoodPad(mood: model.draft.mood, pass: { passing = $0 }, choose: model.choose)
                    .frame(height: min(392, height * 0.45))
                    .transition(.haze)
            case .tags:
                TagTray(model: model).frame(height: min(320, height * 0.42)).transition(.haze)
            case nil:
                EmptyView()
            }
        }
    }

    private var buttons: some View {
        HStack(spacing: 0) {
            IconButton(glyph: .down, label: "Set aside", action: setAside)
            Spacer()
            if case .failed = model.state {} else {
                if model.hasUnkeptChanges {
                    IconButton(glyph: .bin, label: model.isEditing ? "Undo these changes" : "Delete this draft", size: 22, action: throwAway)
                        .padding(.trailing, Space.hair)
                }
                Button(keepTitle, action: advance)
                    .buttonStyle(SolidButtonStyle())
                    .disabled(model.nextStep == .write || model.nextStep == .trim || model.isKeeping)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(minHeight: Self.bar)
        .padding(.leading, Space.regular)
        .padding(.trailing, Space.regular + 4)
    }

    /// The button always says what it will do, so nobody has to guess why a page won't save.
    private var keepTitle: String {
        switch model.nextStep {
        case .chooseMood: tray == .mood ? "Keep" : "Choose a mood"
        case .trim: "Too long"
        case .write, .keep: "Keep"
        }
    }

    private func advance() {
        switch model.nextStep {
        case .write, .trim: isWriting = true
        case .chooseMood: if tray != .mood { show(.mood) }
        case .keep:
            Task {
                guard let entry = await model.keep() else { return }
                isWriting = false
                root.didKeep(entry, isNew: !model.isEditing)
            }
        }
    }

    /// Opening the tray that's already open puts it away and goes back to writing.
    private func show(_ next: ComposeTray) {
        if tray == next {
            isWriting = true
        } else {
            isWriting = false
            move(Motion.settle) { tray = next }
        }
    }

    private func setAside() {
        isWriting = false
        root.closeOverlay()
    }

    private func throwAway() {
        Task {
            guard let thrown = await model.throwAway() else { return }
            isWriting = false
            root.didThrowAway(thrown, target: model.target)
        }
    }
}

@MainActor
private func sample(_ repository: MockJournalRepository, tray: ComposeTray? = nil) -> some View {
    ComposeScreen(
        model: ComposeViewModel(prompt: PromptDeck.standard[0], repository: repository),
        root: RootViewModel(repository: repository), tray: tray
    )
}

private let halfWritten = MockJournalRepository(PreviewJournal.entries, drafts: [.newPage: PreviewJournal.draft])

#Preview("Populated") { sample(halfWritten) }
#Preview("Choosing a mood") { sample(halfWritten, tray: .mood) }
#Preview("Choosing tags") { sample(halfWritten, tray: .tags) }
#Preview("Empty") { sample(PreviewJournal.empty()) }
#Preview("Loading") { sample(PreviewJournal.repository(.stalled)) }
#Preview("Error") { sample(PreviewJournal.repository(.failing)) }
