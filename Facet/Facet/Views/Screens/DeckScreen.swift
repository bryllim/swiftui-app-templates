import SwiftUI

/// One deck: its stone, and every card in it.
struct DeckScreen: View {
    @State var model: DeckViewModel
    var close: () -> Void

    @Environment(\.self) private var environment
    @Environment(Router.self) private var router

    var body: some View {
        ZStack {
            switch model.state {
            case .loading: DeckSkeleton(stone: model.stone).transition(.focus)
            case .empty:
                StateMessage(stone: StoneLook(choice: model.stone, share: 0, mood: .rough), title: "No cards yet",
                             message: "Write them one at a time, or paste a whole list.", actionTitle: "Add a card",
                             action: { router.sheet = .newCard(model.deckID) },
                             otherTitle: "Paste a list") { router.sheet = .paste(model.deckID) }
                    .transition(.focus)
            case .loaded(let page): DeckStage(model: model, page: page).transition(.focus)
            case .failed(let failure): FailureMessage(failure: failure) { await model.retry() }.transition(.focus)
            }
        }
        .overlay(alignment: .top) {
            PageBar(back: close) {
                if model.state.kind == .loaded || model.state.kind == .empty {
                    IconButton(icon: .pencil, label: "Change this deck") { router.sheet = .editDeck(model.deckID) }
                }
                if model.state.kind == .loaded { IconButton(icon: .plus, label: "Add a card") { router.sheet = .newCard(model.deckID) } }
            }
        }
        .onSwipeBack(close)
        .animation(environment.motion(Motion.focus), value: model.state.kind)
        .observing(model)
    }
}

private struct DeckStage: View {
    @Bindable var model: DeckViewModel
    var page: DeckPage

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(Router.self) private var router

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                StoneView(look: StoneLook(choice: page.stone, share: page.share, mood: page.condition.mood), diameter: 196)
                    .frame(maxWidth: .infinity)
                    .frame(height: 236)
                    .padding(.top, Metrics.target - 4)
                Headline(page.name).padding(.top, Metrics.small)
                Text(page.detail).textStyle(.body).foregroundStyle(palette.textQuiet.color).padding(.top, 6)
                if let action = page.action {
                    Button(action) { router.study = DeckRoute(deck: model.deckID, stone: page.stone) }
                        .buttonStyle(PrimaryButtonStyle())
                        .padding(.top, 22)
                }
                SearchField(text: $model.search).padding(.top, 26)
                WordChoice(name: "Cards shown", options: CardFilter.allCases.map { .init(id: $0, title: Wording.filter($0), count: page.counts[$0]) },
                           selection: $model.filter)
                    .padding(.top, 6)
                cards
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.bottom, Metrics.wide * 2)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .fadesUnderBar()
    }

    @ViewBuilder
    private var cards: some View {
        if model.rows.isEmpty {
            VStack(spacing: 18) {
                StoneView(look: .mascot(.waiting), diameter: 92, isTouchable: false).padding(.top, 34)
                Text(model.nothingFound).textStyle(.body).foregroundStyle(palette.textQuiet.color).multilineTextAlignment(.center)
                Button("Show all cards") { withAnimation(environment.motion(Motion.focus)) { model.showAll() } }.buttonStyle(TextButtonStyle())
            }
            .frame(maxWidth: .infinity)
            .transition(.focus)
        } else {
            ForEach(model.rows) { row in
                RowButton { router.sheet = .editCard(row.id, in: model.deckID) } label: { CardLine(row: row) }
                    .accessibilityHint("Opens the card")
            }
            Button("Paste a list") { router.sheet = .paste(model.deckID) }.buttonStyle(TextButtonStyle()).padding(.top, Metrics.medium)
        }
    }
}

private struct SearchField: View {
    @Binding var text: String

    @Environment(\.palette) private var palette
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            IconView(.search, size: 20).foregroundStyle(palette.textQuiet.color)
            TextField("Search the cards", text: $text, prompt: Text("Search the cards").foregroundStyle(palette.textQuiet.color))
                .textFieldStyle(.plain)
                .textStyle(.body)
                .foregroundStyle(palette.text.color)
                .tint(palette.text.color)
                .plainKeyboard()
                .submitLabel(.search)
                .focused($isFocused)
                .accessibilityLabel("Search the cards")
            if !text.isEmpty { IconButton(icon: .close, label: "Clear the search") { text = "" }.padding(.trailing, -10) }
        }
        .frame(minHeight: Metrics.target)
        .overlay(alignment: .bottom) { Rectangle().fill((isFocused ? palette.text : palette.hairline).color).frame(height: 1) }
        .contentShape(.rect)
        .onTapGesture { isFocused = true }
    }
}

private struct DeckSkeleton: View {
    var stone: StoneChoice

    var body: some View {
        Skeleton(label: "Loading the deck") {
            VStack(alignment: .leading, spacing: 0) {
                StoneView(look: StoneLook(choice: stone, share: 0.8, mood: .waiting), diameter: 196, isTouchable: false, entrance: .zero)
                    .frame(maxWidth: .infinity)
                    .frame(height: 236)
                    .padding(.top, Metrics.target - 4)
                SkeletonText("Spanish verbs", .headline).padding(.top, Metrics.small)
                SkeletonText("18 of 38 words known", .body).padding(.top, 6)
                SkeletonBar(width: nil, height: 56).padding(.top, 22)
                SkeletonText("Search the cards", .body).frame(minHeight: Metrics.target).padding(.top, 26)
                SkeletonText("All 38  New 0  Learning 20", .body).frame(minHeight: Metrics.target).padding(.top, 6)
                ForEach(["hablar", "comer"], id: \.self) { word in
                    VStack(alignment: .leading, spacing: 3) {
                        SkeletonText(word, .heading)
                        SkeletonText("to speak", .caption)
                    }
                    .padding(.top, 13).padding(.bottom, 14)
                }
            }
            .padding(.horizontal, Metrics.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

#if DEBUG
#Preview("Loaded") { PreviewStage(.loaded) { app in DeckScreen(model: app.deck(app.sampleRoute)) {} } }
#Preview("Loaded, light") { PreviewStage(.loaded, scheme: .light) { app in DeckScreen(model: app.deck(app.sampleRoute)) {} } }
#Preview("Nothing found") { PreviewStage(.loaded) { app in DeckScreen(model: app.deck(app.sampleRoute, search: "xyz")) {} } }
#Preview("Empty") { PreviewStage(.loaded, hasBareDeck: true) { app in DeckScreen(model: app.deck(app.bareRoute)) {} } }
#Preview("Empty, light") { PreviewStage(.loaded, scheme: .light, hasBareDeck: true) { app in DeckScreen(model: app.deck(app.bareRoute)) {} } }
#Preview("Loading") { PreviewStage(.loading) { app in DeckScreen(model: app.deck(app.sampleRoute)) {} } }
#Preview("Loading, light") { PreviewStage(.loading, scheme: .light) { app in DeckScreen(model: app.deck(app.sampleRoute)) {} } }
#Preview("Error") { PreviewStage(.error) { app in DeckScreen(model: app.deck(app.sampleRoute)) {} } }
#Preview("Error, light") { PreviewStage(.error, scheme: .light) { app in DeckScreen(model: app.deck(app.sampleRoute)) {} } }
#endif
