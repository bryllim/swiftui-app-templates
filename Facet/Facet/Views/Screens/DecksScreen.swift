import SwiftUI

/// Every deck and how much of its stone has been cut.
struct DecksScreen: View {
    let model: DecksViewModel

    @State private var isArranging = false
    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(Router.self) private var router

    var body: some View {
        ZStack {
            switch model.state {
            case .loading: DecksSkeleton().transition(.focus)
            case .empty:
                StateMessage(stone: .mascot(.rough), title: "No decks yet", message: "A deck is a list of words, and a stone to cut from them.",
                             actionTitle: "Make a deck") { router.sheet = .newDeck }
                    .transition(.focus)
            case .loaded(let rows): list(rows).transition(.focus)
            case .failed(let failure): FailureMessage(failure: failure) { await model.retry() }.transition(.focus)
            }
        }
        .overlay(alignment: .top) {
            PageBar {
                IconButton(icon: .sliders, label: "Settings") { router.sheet = .settings }
                if model.state.value != nil { IconButton(icon: .plus, label: "New deck") { router.sheet = .newDeck } }
            }
        }
        .animation(environment.motion(Motion.focus), value: model.state.kind)
        .observing(model)
    }

    private func list(_ rows: [DeckRow]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Headline("Decks").padding(.top, Metrics.target + Metrics.small).padding(.bottom, Metrics.small)
                ProblemLine(problem: model.problem)
                if isArranging {
                    ArrangeList(rows: rows, onMove: model.move, onDrop: { id, place in Task { await model.drop(id, at: place) } },
                                onNudge: { id, step in Task { await model.nudge(id, by: step) } })
                } else {
                    ForEach(rows) { row in
                        RowButton { router.deck = DeckRoute(deck: row.id, stone: row.stone) } label: { DeckLine(row: row) }
                            .accessibilityElement(children: .combine)
                    }
                }
                if rows.count > 1 {
                    Button(isArranging ? "Done" : "Change the order") {
                        withAnimation(environment.motion(Motion.focus)) { isArranging.toggle() }
                    }
                    .buttonStyle(TextButtonStyle())
                    .padding(.top, Metrics.small)
                }
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.bottom, Metrics.wide)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .fadesUnderBar()
        .fadesUnderCrown()
    }
}

private struct DecksSkeleton: View {
    var body: some View {
        Skeleton(label: "Loading your decks") {
            VStack(alignment: .leading, spacing: 0) {
                SkeletonText("Decks", .headline).padding(.top, Metrics.target + Metrics.small).padding(.bottom, Metrics.small)
                ForEach(["Spanish verbs", "Hiragana", "Italian food", "Constellations"], id: \.self) { name in
                    HStack(spacing: 20) {
                        StoneView(look: StoneLook(choice: StoneLook.mascot(.waiting).choice, share: 0.8, mood: .waiting), diameter: 62, isTouchable: false, entrance: .zero)
                        VStack(alignment: .leading, spacing: 2) {
                            SkeletonText(name, .heading)
                            SkeletonText("18 of 38 known", .caption)
                        }
                    }
                    .padding(.vertical, 17)
                }
            }
            .padding(.horizontal, Metrics.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

#if DEBUG
#Preview("Loaded") { PreviewStage(.loaded) { DecksScreen(model: $0.decks) } }
#Preview("Loaded, light") { PreviewStage(.loaded, scheme: .light) { DecksScreen(model: $0.decks) } }
#Preview("Empty") { PreviewStage(.empty) { DecksScreen(model: $0.decks) } }
#Preview("Empty, light") { PreviewStage(.empty, scheme: .light) { DecksScreen(model: $0.decks) } }
#Preview("Loading") { PreviewStage(.loading) { DecksScreen(model: $0.decks) } }
#Preview("Loading, light") { PreviewStage(.loading, scheme: .light) { DecksScreen(model: $0.decks) } }
#Preview("Error") { PreviewStage(.error) { DecksScreen(model: $0.decks) } }
#Preview("Error, light") { PreviewStage(.error, scheme: .light) { DecksScreen(model: $0.decks) } }
#endif
