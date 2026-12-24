import SwiftUI

/// Writes a new card or changes one.
struct CardFormSheet: View {
    @State var model: CardFormViewModel
    let bin: UndoViewModel
    var onDismissed: () -> Void

    var body: some View {
        BottomSheet(title: model.cardID == nil ? "New card" : "Card", onDismissed: onDismissed) {
            SheetStates(state: model.state, gone: LoadFailure(model.cardID == nil ? RepositoryError.deckMissing : .cardMissing), retry: model.retry) {
                CardFormSkeleton()
            } content: { _ in
                CardFields(model: model, bin: bin)
            }
        } footer: {
            if model.state.kind == .loaded { SaveCard(model: model) }
        }
        .task { await model.load() }
        .onDisappear { bin.forget() }
    }
}

private struct CardFields: View {
    @Bindable var model: CardFormViewModel
    let bin: UndoViewModel

    @Environment(\.palette) private var palette
    @Environment(\.dismissSheet) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let history = model.history {
                Text(history).textStyle(.caption).foregroundStyle(palette.textQuiet.color).padding(.bottom, -6)
            }
            VStack(alignment: .leading, spacing: 8) {
                LineField(name: "Word", text: $model.fields.front, isWord: true)
                if let warning = model.warning { Text(warning).textStyle(.caption).foregroundStyle(palette.textQuiet.color).transition(.focus) }
            }
            LineField(name: "Meaning", text: $model.fields.back)
            LineField(name: "Example", text: $model.fields.example, hint: "A sentence with the word in it")
            LineField(name: "What the example means", text: $model.fields.exampleMeaning)
            LineField(name: "Note", text: $model.fields.note, hint: "Anything that helps")
            if let card = model.cardID {
                ProblemLine(problem: bin.problem)
                Button("Delete this card") {
                    Task { if await bin.deleteCard(card, from: model.deckID) { dismiss() } }
                }
                .buttonStyle(TextButtonStyle())
            }
        }
        .padding(.top, Metrics.small)
        .animation(Motion.focus, value: model.warning)
    }
}

private struct SaveCard: View {
    let model: CardFormViewModel

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.dismissSheet) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProblemLine(problem: model.problem)
            if model.added > 0 {
                Text("\(Wording.plural(model.added, "card")) added. Write another, or close.").textStyle(.caption)
                    .foregroundStyle(palette.textQuiet.color).padding(.bottom, 12).transition(.focus)
            }
            Button(model.cardID == nil ? "Add card" : "Save") {
                Task {
                    guard await model.save() else {
                        haptics?.refused()
                        return
                    }
                    haptics?.lit()
                    // A new card is seldom the only one, so the form stays for the next.
                    if model.cardID != nil { dismiss() }
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!model.canSave)
        }
        .animation(Motion.focus, value: model.added)
        .animation(Motion.focus, value: model.problem)
        .padding(.top, Metrics.small)
        .padding(.bottom, Metrics.medium)
    }
}

private struct CardFormSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SkeletonField(name: "Word", like: "hablar", isWord: true)
            SkeletonField(name: "Meaning", like: "to speak")
            SkeletonField(name: "Example", like: "Hablo con mi hermana todos los días.")
            SkeletonField(name: "What the example means", like: "I talk to my sister every day.")
            SkeletonField(name: "Note", like: "Anything that helps")
        }
        .padding(.top, Metrics.small)
        .padding(.bottom, 72)
    }
}

#if DEBUG
#Preview("New") { PreviewStage(.loaded) { app in CardFormSheet(model: app.cardForm(app.sampleRoute.deck, card: nil), bin: app.bin) {} } }
#Preview("Edit, light") { PreviewStage(.loaded, scheme: .light) { app in CardFormSheet(model: app.cardForm(app.sampleRoute.deck, card: app.sampleCard), bin: app.bin) {} } }
#Preview("Gone") { PreviewStage(.loaded) { app in CardFormSheet(model: app.cardForm(app.sampleRoute.deck, card: UUID()), bin: app.bin) {} } }
#Preview("Loading") { PreviewStage(.loading) { app in CardFormSheet(model: app.cardForm(app.sampleRoute.deck, card: app.sampleCard), bin: app.bin) {} } }
#Preview("Error, light") { PreviewStage(.error, scheme: .light) { app in CardFormSheet(model: app.cardForm(app.sampleRoute.deck, card: app.sampleCard), bin: app.bin) {} } }
#endif
