import SwiftUI

/// Stacks what is open: the current section, a deck over it, a study session over that, and a sheet in front.
struct RootView: View {
    let app: AppEnvironment
    /// How sessions and sheets are opened, for debug launches.
    var staging = Staging()

    struct Staging {
        var opening = StudyViewModel.Opening.question
        var mode: StudyMode?
        var showsModes = false
        var typed = ""
        var pasted = ""
        var search = ""
        var filter = CardFilter.all
        var held: Int?
    }

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    var body: some View {
        @Bindable var router = app.router
        ZStack {
            tabs(selection: $router.tab)
                .hiddenFromVoiceOver(router.deck != nil || router.study != nil || router.sheet != nil)
            if let route = router.deck {
                DeckScreen(model: app.deck(route, search: staging.search, filter: staging.filter)) { router.deck = nil }
                    .background { palette.ground.color.ignoresSafeArea() }
                    .hiddenFromVoiceOver(router.study != nil || router.sheet != nil)
                    .id(route.id)
                    .transition(.focus)
            }
            if let route = router.study {
                StudyScreen(model: app.study(route, opening: staging.opening, mode: staging.mode), showsModes: staging.showsModes, typed: staging.typed) {
                    router.study = nil
                }
                .background { palette.ground.color.ignoresSafeArea() }
                .hiddenFromVoiceOver(router.sheet != nil)
                .id(route.id)
                .transition(.focus)
            }
            if router.study == nil {
                UndoBar(model: app.bin, isAboveCrown: router.deck == nil)
                    .padding(.bottom, router.deck == nil ? 74 : Metrics.medium)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .hiddenFromVoiceOver(router.sheet != nil)
            }
            if let route = router.sheet { sheet(route).id(route) }
        }
        .animation(environment.motion(Motion.focus), value: router.study)
        .animation(environment.motion(Motion.focus), value: router.deck)
        .background { palette.ground.color.ignoresSafeArea() }
        .environment(router)
        .environment(\.haptics, app.haptics)
        .task { await app.root.observe() }
        .onChange(of: app.root.hapticsEnabled, initial: true) { _, isOn in app.haptics.isEnabled = isOn }
    }

    private func tabs(selection: Binding<AppTab>) -> some View {
        ZStack {
            switch selection.wrappedValue {
            case .home: HomeScreen(model: app.home).transition(.focus)
            case .decks: DecksScreen(model: app.decks).transition(.focus)
            case .progress: ProgressScreen(model: app.progress, held: staging.held).transition(.focus)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) { NavCrown(selection: selection).frame(maxWidth: .infinity) }
        .animation(environment.motion(Motion.focus), value: selection.wrappedValue)
        // The keyboard belongs to whatever is in front, and must not push the crown up behind it.
        .ignoresSafeArea(.keyboard)
    }

    @ViewBuilder
    private func sheet(_ route: SheetRoute) -> some View {
        let router = app.router
        let dismissed = { router.sheet = nil }
        switch route {
        case .newDeck:
            DeckFormSheet(model: app.deckForm(nil), bin: app.bin, onMade: { router.deck = DeckRoute(deck: $0.id, stone: $0.stone) }, onDismissed: dismissed)
        case .editDeck(let deck):
            DeckFormSheet(model: app.deckForm(deck), bin: app.bin, onDeleted: { router.deck = nil }, onDismissed: dismissed)
        case .newCard(let deck): CardFormSheet(model: app.cardForm(deck, card: nil), bin: app.bin, onDismissed: dismissed)
        case .editCard(let card, let deck): CardFormSheet(model: app.cardForm(deck, card: card), bin: app.bin, onDismissed: dismissed)
        case .paste(let deck): ImportSheet(model: app.paste(deck), pasted: staging.pasted, onDismissed: dismissed)
        case .settings: SettingsSheet(model: app.settings(), onDismissed: dismissed)
        case .startOver:
            // Whatever deck was open is not in the library that begins now.
            StartOverSheet(model: app.startOver(), onStarted: { (router.deck, router.study) = (nil, nil) }, onDismissed: dismissed)
        }
    }
}

#if DEBUG
#Preview("App") { PreviewStage(.loaded) { RootView(app: $0) } }
#Preview("App, light") { PreviewStage(.loaded, scheme: .light) { RootView(app: $0) } }
#endif
