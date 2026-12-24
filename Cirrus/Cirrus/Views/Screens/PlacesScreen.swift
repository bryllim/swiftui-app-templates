import SwiftUI

/// Every place someone follows, one sky above another.
struct PlacesScreen: View {
    var model: PlacesViewModel
    var router: Router

    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics
    @Environment(\.accessibilityVoiceOverEnabled) private var speaks
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title) private var titleSize: CGFloat = 28

    var body: some View {
        ZStack(alignment: .top) {
            Ink.night.ignoresSafeArea()
            page
            header
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        .foregroundStyle(Ink.light)
        .environment(\.ink, Ink(isLight: true))
        .environment(\.colorScheme, .dark)
        .preference(key: StatusInk.self, value: true)
        .animation(environment.motion(Motion.settle), value: model.rows.map(\.id))
        .animation(environment.motion(Motion.words), value: stage)
        .animation(environment.motion(Motion.words), value: model.isArranging)
        .animation(environment.motion(Motion.words), value: model.removed)
        .animation(environment.motion(Motion.words), value: model.notice)
        .task { await model.load() }
        .onChange(of: speaks, initial: true) { model.keepsUndo = speaks }
        .onChange(of: model.removed) { _, place in if let place { AccessibilityNotification.Announcement("\(place.name) removed. Undo is near the end of the page").post() } }
        .onChange(of: model.notice) { _, notice in if let notice { AccessibilityNotification.Announcement(notice).post() } }
        .accessibilityAction(.escape, close)
    }

    private var stage: Int {
        switch model.state {
        case .loading: 0
        case .empty: 1
        case .loaded: 2
        case .failed: 3
        }
    }

    private var top: CGFloat { min(titleSize, 60) + 40 }

    @ViewBuilder
    private var page: some View {
        switch model.state {
        case .loading: ScrollView { PlacesWaiting().padding(.top, top) }.scrollDisabled(true).transition(.opacity)
        case .loaded:
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // Beside the title there is no room for it at the largest sizes.
                    if typeSize.isAccessibilitySize { arrange.padding(.horizontal, Metrics.margin) }
                    PlaceList(model: model, open: open)
                }
                .padding(.top, top).padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .transition(.opacity)
        case .empty: Message(mood: .fair, title: "No places yet", text: "Add one to see its sky here.").transition(.opacity)
        case .failed(let failure):
            Message(mood: .lost, title: failure.title, text: failure.message).transition(.opacity).onAppear { haptics?.refused() }
        }
    }

    @ViewBuilder
    private var arrange: some View {
        if model.rows.count > 1 || model.isArranging {
            Button { model.isArranging.toggle() } label: {
                Text(model.isArranging ? "Done" : "Arrange").typeStyle(.body).frame(minWidth: Metrics.target, minHeight: Metrics.target).contentShape(.rect)
            }
            .buttonStyle(PressStyle())
        }
    }

    private var header: some View {
        HStack(spacing: 4) {
            Text("Places").typeStyle(.title).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if !typeSize.isAccessibilitySize { arrange }
            IconButton(icon: .close, label: "Close", action: close)
        }
        .padding(.leading, Metrics.margin)
        .padding(.trailing, Metrics.margin - 10)
        .frame(height: top)
        .background {
            // Strips fade out under the title.
            LinearGradient(stops: [.init(color: Ink.night, location: 0), .init(color: Ink.night.opacity(0.92), location: 0.70), .init(color: Ink.night.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .padding(.bottom, -14).ignoresSafeArea().allowsHitTesting(false)
        }
    }

    private var foot: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let notice = model.notice {
                Text(notice).typeStyle(.caption).fixedSize(horizontal: false, vertical: true).padding(.vertical, 8).transition(.opacity)
            }
            if let removed = model.removed {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    Text("\(removed.name) removed").typeStyle(.body).fixedSize(horizontal: false, vertical: true)
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    Button { Task { await model.undo() } } label: { Text("Undo").typeStyle(.button).underline().frame(minWidth: Metrics.target, minHeight: Metrics.target, alignment: .trailing).contentShape(.rect) }
                        .buttonStyle(PressStyle())
                }
                .transition(.opacity)
            }
            switch model.state {
            case .failed(let failure):
                PrimaryButton(title: "Try again") { Task { await model.load() } }
                if failure.canStartOver { QuietButton(title: "Start with no places") { router.sheet = .startOver } }
            case .loading: EmptyView()
            default: PrimaryButton(title: "Add a place") { router.sheet = .search }
            }
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, 26)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .background {
            // The fade is over before the first word starts, however many lines there are.
            VStack(spacing: 0) {
                LinearGradient(colors: [Ink.night.opacity(0), Ink.night], startPoint: .top, endPoint: .bottom).frame(height: 26)
                Ink.night
            }
            .ignoresSafeArea().allowsHitTesting(false)
        }
    }

    private func open(_ row: PlaceRow) {
        haptics?.settle()
        Task {
            if await model.open(row.id) { close() }
        }
    }

    private func close() {
        model.isArranging = false
        withAnimation(environment.motion(Motion.settle)) { router.showsPlaces = false }
    }
}

/// Strips that have not arrived, in the places they will take.
private struct PlacesWaiting: View {
    @Environment(\.accessibilityVoiceOverEnabled) private var speaks
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        BarText("Lisbon", style: .heading)
                        BarText("12:40 pm", style: .caption)
                    }
                    BarText("20°", style: .place)
                    BarText("Some cloud, dry all day", style: .caption)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Metrics.margin)
                .frame(height: PlaceStrip.height(typeSize))
                .overlay(alignment: .bottom) { Rectangle().frame(height: 1).opacity(0.08) }
            }
        }
        .waiting("Fetching your places")
    }
}

#if DEBUG
#Preview("Places") { PreviewStage(screen: .places) }
#Preview("Arranging") { PreviewStage(screen: .arrange) }
#Preview("One not arrived") { PreviewStage(.partial, screen: .places) }
#Preview("Loading") { PreviewStage(.loading, screen: .places) }
#Preview("Empty") { PreviewStage(.empty, screen: .places) }
#Preview("Error, light") { PreviewStage(.error, screen: .places, scheme: .light) }
#endif
