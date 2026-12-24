import Pressroom
import SwiftUI

/// The whole app is one room. Screens change what is in it; the room, and the record on the deck, stay.
struct RootView: View {
    var app: AppEnvironment

    @Environment(\.self) private var environment
    @Environment(\.scenePhase) private var phase
    @Environment(\.displayScale) private var scale
    @State private var place: Place
    /// How far the player is open.
    @State private var lift: Double
    @State private var origin = DeckStage.Origin.rim
    /// How far the record on the shelf has been pulled down.
    @State private var pull: CGFloat = 0
    /// How far the record on the deck has been pushed aside.
    @State private var slide: CGFloat = 0
    /// How far down the page the screen has been read.
    @State private var scroll: CGFloat = 0
    @State private var motion = DeckMotion()
    @State private var leaving: Leaving?
    @State private var sheet: Sheet?

    /// A record on its way out while another takes its place.
    private struct Leaving {
        var look: RecordLook
        var isOpen: Bool
        var angle: Double
        var progress = 0.0
    }

    init(app: AppEnvironment) {
        self.app = app
        _place = State(initialValue: app.opening.place)
        _lift = State(initialValue: app.opening.isPlayerOpen ? 1 : 0)
        _sheet = State(initialValue: app.opening.sheet)
    }

    var body: some View {
        ZStack {
            GeometryReader { proxy in
                let layout = StageLayout(size: CGSize(width: proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing,
                                                      height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom),
                                         top: proxy.safeAreaInsets.top, bottom: proxy.safeAreaInsets.bottom, isLargeText: environment.dynamicTypeSize.isAccessibilitySize)
                stage(layout).frame(width: layout.size.width, height: layout.size.height).ignoresSafeArea()
            }
            // Typing in a sheet must not squeeze the room behind it.
            .ignoresSafeArea(.keyboard)
            .hiddenFromVoiceOver(sheet != nil)
            SheetHost(app: app, sheet: $sheet, goToShelf: goToShelf) { id in
                go(to: .mixes)
                if let index = app.mixes.mixes.firstIndex(where: { $0.id == id }) { app.mixes.facing = index }
            }
            // Clear of the rim. A sheet has one of its own, because nothing outside it can be reached while it is up.
            ZStack {
                if sheet == nil { UndoBar(undo: app.undo).padding(.bottom, app.player.album == nil ? 18 : 96).transition(.opacity) }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .animation(environment.motion(Motion.fade), value: sheet == nil)
        }
        .environment(app.undo)
        .onChange(of: app.undo.offer?.id) { if let text = app.undo.offer?.text { AccessibilityNotification.Announcement("\(text). Undo is available.").post() } }
        .environment(\.haptics, app.haptics)
        .followsTouches()
        .environment(\.startOver) { sheet = .startOver }
        .task { await app.shelf.load() }
        .task(id: place) {
            // Read again on every visit, because playing something changes what is on them.
            if place == .mixes, app.mixes.state.value == nil { await app.mixes.load() }
            if place == .listening { await app.listening.load() }
        }
        .onChange(of: phase) { _, new in
            if new != .active { app.player.save() }
            // Music goes on behind other apps, where nobody is looking at records.
            if new == .background { Prints.tidy() }
        }
    }

    private func stage(_ layout: StageLayout) -> some View {
        ZStack {
            Room(layout: layout, tilt: isLookingDown ? 1 : lift, lamp: isLit ? 1 : 0.5, scroll: max(scroll, 0), isPlain: isList && lift == 0, isForMessage: isMessage && lift == 0)
            screen(layout).allowsHitTesting(lift < 0.5).hiddenFromVoiceOver(lift > 0.5)
            // Pages go up behind the words at the top, so the light goes down there first.
            TopFade(layout: layout, scroll: scroll).opacity(max(1 - lift * 2, 0))
            NavWords(place: Binding { place } set: { go(to: $0) }, layout: layout) { trailing }
                .fade(lift, from: 0.4, to: 0).allowsHitTesting(lift < 0.5).hiddenFromVoiceOver(lift > 0.5)
            if let leaving { LeavingRecord(look: leaving.look, layout: layout, isOpen: leaving.isOpen, angle: leaving.angle, progress: leaving.progress) }
            if let album = app.player.album {
                deck(RecordLook(album, side: app.player.side), layout)
            } else if lift > 0 {
                BareDeck(readiness: Readiness(app.shelf.state), layout: layout, retry: reload, close: goToShelf).fade(lift, from: 0.6, to: 1)
            }
        }
        .onChange(of: app.player.album) { old, new in changed(from: old, to: new) }
        .task(id: Preparation(album: app.shelf.current?.id, isOnDeck: app.player.album != nil, isNight: environment.colorScheme == .dark)) { await prepare(layout) }
    }

    @ViewBuilder private var trailing: some View {
        switch place {
        case .shelf where app.shelf.state.value != nil:
            IconButton(icon: app.shelf.isList ? .shelf : .list, name: app.shelf.isList ? "Show the shelf" : "Show as a list") {
                withAnimation(environment.motion(Motion.fade)) { app.shelf.isList.toggle() }
            }
        case .mixes where app.mixes.state.value != nil: IconButton(icon: .plus, name: "New mix") { sheet = .newMix([]) }
        default: EmptyView()
        }
    }

    // MARK: What the room looks like

    private var isList: Bool { place == .shelf && app.shelf.isList }
    private var isLit: Bool { place != .shelf || app.shelf.state.value != nil }

    /// A message with a record lying down is seen from above. Records that stand are seen from in front.
    private var isMessage: Bool {
        if lift == 1, app.player.album == nil { return !app.shelf.state.isLoading }
        return switch place {
        case .shelf: app.shelf.state.isFailed
        case .mixes: app.mixes.state.isFailed
        case .listening: app.listening.state.isFailed || app.listening.state.isEmpty
        }
    }

    private var isLookingDown: Bool { isMessage }

    /// How much of the foot of the screen a page has to leave alone.
    private func bottomSpace(_ layout: StageLayout) -> CGFloat { app.player.album == nil ? layout.bottom + 26 : layout.peek + 30 }

    @ViewBuilder private func screen(_ layout: StageLayout) -> some View {
        let space = bottomSpace(layout)
        switch place {
        case .shelf: shelf(layout, space)
        case .mixes:
            MixesScreen(mixes: app.mixes, player: app.player, layout: layout, lift: lift, bottomSpace: space, pull: $pull, scroll: $scroll,
                        play: { play($0, from: $1, isFromShelf: $1 == nil && scroll < 1) }, open: { sheet = $0 }, make: { sheet = .newMix([]) }, retry: reload)
        case .listening:
            ListeningScreen(listening: app.listening, layout: layout, bottomSpace: space, scroll: $scroll, show: { album in
                if let index = app.shelf.albums.firstIndex(where: { $0.id == album.id }) { app.shelf.facing = index }
                goToShelf()
            }, goToShelf: goToShelf, retry: reload).fade(lift, from: 0.4, to: 0)
        }
    }

    @ViewBuilder private func shelf(_ layout: StageLayout, _ space: CGFloat) -> some View {
        switch app.shelf.state {
        case .loading: if app.shelf.isList { ListSkeleton(layout: layout) } else if lift < 1 { ShelfSkeleton(layout: layout) }
        case .empty:
            StateMessage(mood: .sleeved, title: "The shelf is empty", message: "Every record has been taken off it. They all came with the app, so none are lost.",
                         action: "Put them back", layout: layout, scroll: $scroll) { Task { await app.shelf.putBack() } }.fade(lift, from: 0.4, to: 0)
        case .failed(let failure):
            StateMessage(mood: .warped, title: "The shelf didn't load", message: "Nothing has been lost. The records are still on this phone.",
                         action: "Try again", layout: layout, failure: failure, scroll: $scroll, perform: reload).fade(lift, from: 0.4, to: 0)
        case .loaded(let albums):
            if app.shelf.isList {
                ShelfList(shelf: app.shelf, layout: layout, bottomSpace: space) { play($0) }.fade(lift, from: 0.4, to: 0)
            } else {
                ShelfScreen(shelf: app.shelf, player: app.player, layout: layout, looks: albums.map { RecordLook($0) }, lift: lift, bottomSpace: space, pull: $pull, scroll: $scroll,
                            play: { play($0, from: $1, isFromShelf: $1 == nil && scroll < 1) }, more: { sheet = .track($0) })
            }
        }
    }

    @ViewBuilder private func deck(_ look: RecordLook, _ layout: StageLayout) -> some View {
        let isOpen = lift > 0.5
        DeckStage(player: app.player, look: look, layout: layout, lift: lift, origin: origin, slide: slide, pull: pull, motion: motion)
        if isOpen {
            DeckTouch(player: app.player, layout: layout, motion: motion, slide: $slide)
        }
        PlayerScreen(player: app.player, layout: layout, open: { sheet = $0 }, close: close)
            .background {
                // Pulling down anywhere that is not the record puts the player away.
                Color.clear.contentShape(PlayerGround(layout: layout))
                    .gesture(DragGesture(minimumDistance: 12).onChanged { lift = min(max(1 - max($0.translation.height, 0) / (layout.size.height * 0.6), 0), 1) }
                        .onEnded { $0.predictedEndTranslation.height > 160 ? close() : open() })
            }
            .fade(lift, from: 0.6, to: 1).allowsHitTesting(isOpen).hiddenFromVoiceOver(!isOpen)
        if origin != .shelf {
            // Not until the rim they stand on is there.
            RimControls(player: app.player, look: look, layout: layout, open: open,
                        pulled: { lift = min(max($0 / (layout.size.height * 0.6), 0), 1) }, released: { $0 > 90 ? open() : close() })
                .fade(lift, from: 0.25, to: 0).opacity(origin == .below ? 0 : 1).allowsHitTesting(!isOpen).hiddenFromVoiceOver(isOpen)
        }
    }

    private func reload() { Task { await app.reload() } }

    // MARK: Going places

    private func go(to new: Place) {
        withAnimation(environment.motion(Motion.fade)) { place = new }
        if lift > 0 { close() }
    }

    private func goToShelf() {
        app.shelf.isList = false
        go(to: .shelf)
    }

    // MARK: Moving the record

    private func play(_ album: Album, from track: Track.ID? = nil, isFromShelf: Bool = false) {
        // Already on the deck: go to the track, or simply go to the deck.
        if app.player.album?.id == album.id {
            if let track, track != app.player.track?.id { app.player.play(album, from: track) } else if !app.player.isPlaying { app.player.play() }
            // Choosing a track from the page leaves you on the page.
            if track == nil { open() }
            return
        }
        if app.player.album != nil { leave(isOpen: false) }
        origin = isFromShelf ? .shelf : .below
        app.player.play(album, from: track)
        lift = 0
        if track == nil { open() } else { rise() }
    }

    /// Sends the record that is on the deck away. The next one can arrive while it goes.
    private func leave(isOpen: Bool, _ old: Album? = nil) {
        guard let album = old ?? app.player.album else { return }
        leaving = Leaving(look: RecordLook(album, side: app.player.side), isOpen: isOpen, angle: motion.angle)
        withAnimation(environment.motion(.easeIn(duration: 0.26))) { leaving?.progress = 1 } completion: { leaving = nil }
    }

    /// The queue has moved on to another record by itself, so nobody's hand is there to change them over.
    private func changed(from old: Album?, to new: Album?) {
        guard leaving == nil, origin == .rim, slide == 0, let old, let new, old.id != new.id else { return }
        leave(isOpen: lift > 0.5, old)
        if lift > 0.5 {
            slide = 520
            withAnimation(environment.motion(Motion.carry)) { slide = 0 }
        } else { rise() }
    }

    /// Brings a record that is out of sight up until its rim shows.
    private func rise() {
        origin = .below
        withAnimation(environment.motion(Motion.carry)) { origin = .rim } completion: { arrive() }
    }

    private func open() {
        withAnimation(environment.motion(Motion.carry)) { lift = 1 } completion: { arrive() }
    }

    private func close() {
        arrive()
        withAnimation(environment.motion(Motion.carry)) { lift = 0 }
    }

    /// Once a record is on the deck it no longer matters where it came from: it will be put away along the bottom.
    private func arrive() { (origin, pull) = (.rim, 0) }

    // MARK: Getting ready

    private struct Preparation: Hashable {
        var album: Album.ID?
        var isOnDeck: Bool
        var isNight: Bool
    }

    /// Presses the record facing you at the player's size and, with nothing on the deck, has its first track played in, so that
    /// both are there if it is chosen. Only for a record that has been faced for a while, and only when nothing else needs doing.
    private func prepare(_ layout: StageLayout) async {
        guard let album = app.shelf.current else { return }
        try? await Task.sleep(for: .milliseconds(1200))
        guard !Task.isCancelled else { return }
        let isNight = environment.colorScheme == .dark
        for request in RecordLook(album).prints(radius: Int((layout.deckRadius * scale).rounded()), view: .deck, isNight: isNight) {
            await Prints.develop(request, priority: .utility)
            if Task.isCancelled { return }
        }
        if app.player.album == nil { app.player.prepare(album) }
    }
}

/// The player's screen without the record, the arm and the controls.
private struct PlayerGround: Shape {
    var layout: StageLayout
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.addRect(CGRect(x: 0, y: 0, width: rect.width, height: layout.top + 48))
            path.addRect(CGRect(x: 0, y: layout.wordsTop - 16, width: rect.width, height: 76))
        }
    }
}
