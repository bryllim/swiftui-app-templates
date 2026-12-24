import SwiftUI

/// Turns pasted text into cards, showing what will come of it first.
struct ImportSheet: View {
    @State var model: ImportViewModel
    /// Text already in place, for pictures.
    var pasted = ""
    var onDismissed: () -> Void

    var body: some View {
        BottomSheet(title: "Paste a list", onDismissed: onDismissed) {
            SheetStates(state: model.state, gone: LoadFailure(RepositoryError.deckMissing), retry: model.retry) {
                ImportSkeleton()
            } content: { _ in
                ImportFields(model: model)
            }
        } footer: {
            if model.state.kind == .loaded { AddCards(model: model) }
        }
        .task {
            await model.load()
            if !pasted.isEmpty { model.text = pasted }
        }
    }
}

private struct ImportFields: View {
    @Bindable var model: ImportViewModel

    @Environment(\.palette) private var palette

    /// Enough to see that the columns were read the right way round.
    private static let shown = 40

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("A word and its meaning on each line, with a tab, comma or dash between them. Anything after a third mark becomes the example.")
                .textStyle(.caption).foregroundStyle(palette.textQuiet.color)
            LineField(name: "Your list", text: $model.text, hint: "hablar, to speak", lines: 4)
            if model.found.rows.isEmpty { nothing } else { preview }
        }
        .padding(.top, 2)
        .animation(Motion.focus, value: model.found.rows.isEmpty)
    }

    private var nothing: some View {
        HStack(spacing: 18) {
            StoneView(look: .mascot(model.text.isEmpty ? .rough : .dull), diameter: 64, castsLight: false, isTouchable: false)
            Text(model.text.isEmpty ? "The cards will be shown here before they are added." : "No line has both a word and a meaning yet.")
                .textStyle(.body).foregroundStyle(palette.textQuiet.color)
        }
        .padding(.vertical, Metrics.small)
        .transition(.focus)
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let leftOut = model.leftOut {
                Text(leftOut).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                    .fixedSize(horizontal: false, vertical: true).padding(.bottom, 12)
            }
            ForEach(model.found.rows.prefix(Self.shown)) { row in
                HStack(alignment: .firstTextBaseline, spacing: Metrics.medium) {
                    Text(row.front).textStyle(.bodyStrong).foregroundStyle(palette.text.color).frame(maxWidth: .infinity, alignment: .leading)
                    Text(row.back).textStyle(.body).foregroundStyle(palette.textQuiet.color).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 11)
                .overlay(alignment: .top) { Rectangle().fill(palette.hairline.color).frame(height: 1) }
                .accessibilityElement(children: .combine)
            }
            if model.found.rows.count > Self.shown {
                Text("And \(model.found.rows.count - Self.shown) more.").textStyle(.caption).foregroundStyle(palette.textQuiet.color).padding(.top, 10)
            }
        }
        .transition(.focus)
    }
}

private struct AddCards: View {
    let model: ImportViewModel

    @Environment(\.haptics) private var haptics
    @Environment(\.dismissSheet) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ProblemLine(problem: model.problem)
            Button(model.action ?? "Add cards") {
                Task {
                    guard await model.add() else {
                        haptics?.refused()
                        return
                    }
                    haptics?.lit()
                    dismiss()
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(model.action == nil)
        }
        .animation(Motion.focus, value: model.problem)
        .padding(.top, Metrics.small)
        .padding(.bottom, Metrics.medium)
    }
}

private struct ImportSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SkeletonText("A word and its meaning on each line, with a tab, comma or dash between them.", .caption)
            SkeletonField(name: "Your list", like: "hablar, to speak")
        }
        .padding(.bottom, 170)
    }
}

#if DEBUG
#Preview("Empty") { PreviewStage(.loaded, hasBareDeck: true) { app in ImportSheet(model: app.paste(app.bareRoute.deck)) {} } }
#Preview("Preview, light") { PreviewStage(.loaded, scheme: .light, hasBareDeck: true) { app in ImportSheet(model: app.paste(app.bareRoute.deck), pasted: LaunchOptions.list) {} } }
#Preview("Loading") { PreviewStage(.loading) { app in ImportSheet(model: app.paste(app.bareRoute.deck)) {} } }
#Preview("Error, light") { PreviewStage(.error, scheme: .light, hasBareDeck: true) { app in ImportSheet(model: app.paste(app.bareRoute.deck)) {} } }
#endif
