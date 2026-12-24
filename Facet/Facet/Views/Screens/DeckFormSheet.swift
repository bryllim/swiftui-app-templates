import SwiftUI

/// Makes a deck, or changes the name, stone and language of one.
struct DeckFormSheet: View {
    @State var model: DeckFormViewModel
    let bin: UndoViewModel
    /// Called with a deck that has just been made.
    var onMade: (Deck) -> Void = { _ in }
    var onDeleted: () -> Void = {}
    var onDismissed: () -> Void

    var body: some View {
        BottomSheet(title: model.deckID == nil ? "New deck" : "Deck", onDismissed: onDismissed) {
            SheetStates(state: model.state, gone: LoadFailure(RepositoryError.deckMissing), retry: model.retry) {
                DeckFormSkeleton()
            } content: { _ in
                DeckFields(model: model, bin: bin, onDeleted: onDeleted)
            }
        } footer: {
            if model.state.kind == .loaded { SaveDeck(model: model, onMade: onMade) }
        }
        .task { await model.load() }
        .onDisappear { bin.forget() }
    }
}

/// Small enough that deleting the deck is in sight, and not something to be found by scrolling.
private enum DeckFormMetrics {
    static let stone: CGFloat = 104
    static let gap: CGFloat = 20
}

private struct DeckFields: View {
    @Bindable var model: DeckFormViewModel
    let bin: UndoViewModel
    var onDeleted: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.dismissSheet) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: DeckFormMetrics.gap) {
            StoneView(look: StoneLook(choice: model.stone, share: 1, mood: .studying), diameter: DeckFormMetrics.stone)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            LineField(name: "Name", text: $model.name, hint: "What the words have in common")
            StoneChooser(stone: $model.stone)
            VStack(alignment: .leading, spacing: 2) {
                Text("Read aloud in").textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                WordChoice(name: "Read aloud in", options: [.init(id: String?.none, title: "No language")]
                    + DeckFormViewModel.languages.map { .init(id: $0.id, title: $0.name) }, selection: $model.language)
            }
            if let deck = model.deckID {
                ProblemLine(problem: bin.problem)
                Button("Delete this deck") {
                    Task {
                        guard await bin.deleteDeck(deck) else { return }
                        onDeleted()
                        dismiss()
                    }
                }
                .buttonStyle(TextButtonStyle())
            }
        }
    }
}

private struct SaveDeck: View {
    let model: DeckFormViewModel
    var onMade: (Deck) -> Void

    @Environment(\.haptics) private var haptics
    @Environment(\.dismissSheet) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ProblemLine(problem: model.problem)
            Button(model.deckID == nil ? "Make the deck" : "Save") {
                Task {
                    guard let deck = await model.save() else {
                        haptics?.refused()
                        return
                    }
                    haptics?.lit()
                    if model.deckID == nil { onMade(deck) }
                    dismiss()
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!model.canSave)
        }
        .animation(Motion.focus, value: model.problem)
        .padding(.top, Metrics.small)
        .padding(.bottom, Metrics.medium)
    }
}

private struct DeckFormSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: DeckFormMetrics.gap) {
            StoneView(look: .mascot(.waiting), diameter: DeckFormMetrics.stone, isTouchable: false, entrance: .zero)
                .frame(maxWidth: .infinity).padding(.vertical, 6)
            SkeletonField(name: "Name", like: "Spanish verbs")
            ForEach(0..<2, id: \.self) { _ in
                HStack(spacing: 26) { ForEach(0..<4, id: \.self) { _ in SkeletonBar(width: 44, height: 68) } }
            }
            SkeletonField(name: "Read aloud in", like: "No language, Spanish, French")
        }
        .padding(.bottom, 72)
    }
}

#if DEBUG
#Preview("New") { PreviewStage(.loaded) { app in DeckFormSheet(model: app.deckForm(nil), bin: app.bin) {} } }
#Preview("Edit, light") { PreviewStage(.loaded, scheme: .light) { app in DeckFormSheet(model: app.deckForm(app.sampleRoute.deck), bin: app.bin) {} } }
#Preview("Gone") { PreviewStage(.loaded) { app in DeckFormSheet(model: app.deckForm(UUID()), bin: app.bin) {} } }
#Preview("Loading, light") { PreviewStage(.loading, scheme: .light) { app in DeckFormSheet(model: app.deckForm(app.sampleRoute.deck), bin: app.bin) {} } }
#Preview("Error") { PreviewStage(.error) { app in DeckFormSheet(model: app.deckForm(app.sampleRoute.deck), bin: app.bin) {} } }
#endif
