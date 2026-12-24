import SwiftUI

/// Home. The days as a pile of vellum, or, pulled back, as months of small lights.
struct PagesScreen: View {
    let model: PagesViewModel
    let root: RootViewModel
    /// The mood of the sheet on top, reported up so the light behind everything can follow it.
    let light: (MoodBlend, Double) -> Void

    @State private var focus = 0
    @State private var pull: CGFloat = 0
    @State private var fingers = Fingers()
    /// 0 is the pile, 1 is the months. In between while two fingers are down.
    @State private var distance: Double
    @State private var isMonth: Bool
    @Shades private var shades
    @Environment(\.move) private var move
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: PagesViewModel, root: RootViewModel, startsOnMonths: Bool = false, light: @escaping (MoodBlend, Double) -> Void = { _, _ in }) {
        self.model = model
        self.root = root
        self.light = light
        _isMonth = State(initialValue: startsOnMonths)
        _distance = State(initialValue: startsOnMonths ? 1 : 0)
    }

    /// Height of the row at the top, below the clock.
    static let header: CGFloat = 56

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let screen = CGSize(width: proxy.size.width, height: proxy.size.height + insets.top + insets.bottom)
            ZStack(alignment: .top) {
                page(screen: screen, top: insets.top + Self.header, insets: insets)
                    .frame(width: screen.width, height: screen.height)
                    .mask { fades(top: insets.top, bottom: insets.bottom, screen: screen) }
                header.padding(.top, insets.top)
            }
            .ignoresSafeArea()
        }
        .onChange(of: lit, initial: true) { _, lit in light(lit.blend, lit.presence) }
    }

    // MARK: Light

    private struct Lit: Equatable { var blend: MoodBlend; var presence: Double }

    /// Pulled back to months the light behind drops, or it would drown the small ones.
    private var lit: Lit {
        switch model.state {
        case .loading: Lit(blend: MoodBlend(.clear), presence: 0.6)
        case .empty: Lit(blend: MoodBlend(.calm), presence: 0.85)
        case .failed: Lit(blend: MoodBlend(.clear), presence: 0.35)
        case .loaded(let content): Lit(blend: MoodBlend(mood(in: content)), presence: isMonth ? 0.5 : 1)
        }
    }

    private func mood(in content: PagesContent) -> Mood {
        let sheets = content.sheets
        return sheets.indices.contains(focus) ? sheets[focus].mood ?? .clear : .clear
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 0) {
            Text(monthTitle)
                .typeset(.aside)
                .foregroundStyle(shades.strong)
                .lineLimit(1)
                .id(monthTitle)
                .transition(.haze)
                .opacity(1 - distance)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHidden(distance > 0.5)
            Spacer(minLength: Space.small)
            if model.state.value != nil {
                IconButton(glyph: .search, label: "Search", action: root.search)
                IconButton(glyph: isMonth ? .sheets : .lights, label: isMonth ? "Show days" : "Show months") { show(months: !isMonth) }
            }
        }
        .animation(Motion.calmed(Motion.settle, reduceMotion), value: monthTitle)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.leading, Space.margin)
        .padding(.trailing, Space.regular)
        .frame(height: Self.header - Space.small)
    }

    /// The month of the sheet on top. An older page come back doesn't change what month it is.
    private var monthTitle: String {
        guard case .loaded(let content) = model.state else { return "" }
        let sheets = content.sheets
        var day = content.today
        if sheets.indices.contains(focus), case .day(let page) = sheets[focus] { day = page.day }
        return day.year == content.today.year ? DayText.month(day.yearMonth) : DayText.monthAndYear(day.yearMonth)
    }

    // MARK: The page

    @ViewBuilder
    private func page(screen: CGSize, top: CGFloat, insets: EdgeInsets) -> some View {
        switch model.state {
        case .loading: loading(top: top)
        case .empty:
            MessageOverBar(message: StateMessage(
                poise: .waiting, sky: MoodBlend(.calm), title: "Nothing written yet",
                message: "Write one thing about today. It will leave a colour here.", actionTitle: "Write the first page"
            ) { root.write() }, insets: insets)
        case .failed(let failure):
            MessageOverBar(message: StateMessage(failure: failure, retry: model.load, startOver: root.askToStartOver), insets: insets)
        case .loaded(let content): loaded(content, screen: screen, top: top)
        }
    }

    private func loaded(_ content: PagesContent, screen: CGSize, top: CGFloat) -> some View {
        ZStack(alignment: .top) {
            if distance < 1 {
                ZStack(alignment: .top) {
                    PulledSheet(pull: pull, question: content.draft?.prompt ?? model.prompt, screen: screen, top: top)
                    SheetStack(model: model, content: content, root: root, screen: screen, top: top, focus: $focus, pull: $pull, fingers: fingers)
                }
                .modifier(Receding(distance: distance, isNear: true))
                .accessibilityHidden(isMonth)
            }
            if distance > 0 {
                MonthLights(months: content.months, today: content.today, top: top + Space.small) { day in fingers.tap { root.read(.day(day)) } }
                    .modifier(Receding(distance: distance, isNear: false))
                    .accessibilityHidden(!isMonth)
            }
        }
        .simultaneousGesture(pinch)
        .background { FingerCounter(fingers: fingers) }
        .accessibilityAction(named: isMonth ? "Show days" : "Show months") { show(months: !isMonth) }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let moved = isMonth ? 1 - (value.magnification - 1) / 1.2 : (1 - value.magnification) / 0.55
                distance = min(1, max(0, moved))
            }
            .onEnded { value in show(months: isMonth ? distance > 0.65 : distance > 0.35) }
    }

    private func show(months: Bool) {
        move(Motion.settle) {
            isMonth = months
            distance = months ? 1 : 0
        }
    }

    private func loading(top: CGFloat) -> some View {
        Group {
            if isMonth {
                // The screen has room for two months, and which days they hold is known already.
                let now = model.today.yearMonth
                MonthLights(
                    months: [now, now.adding(months: -1)].map { JournalMonth(month: $0, entries: []) }, today: model.today,
                    top: top + Space.small, isWaiting: true, open: { _ in }
                )
                .scrollDisabled(true)
            } else {
                WaitingPile().padding(.top, top)
            }
        }
        // Held by its top, even when large type makes the pile taller than the screen.
        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading your journal")
    }

    /// Everything passes out of sight under the clock and under the writing button. Only the far edges of the pile
    /// show faintly behind the words beside the button. Anything with words or drops of its own is gone by then.
    private func fades(top: CGFloat, bottom: CGFloat, screen: CGSize) -> some View {
        let bar = 1 - (WritingBar.height + bottom) / screen.height
        let isPile = !isMonth && model.state.value != nil
        // A message only comes near when type is very large, and its button must never look faded.
        let reach = model.state.value == nil && !model.state.isLoading ? 0.03 : 0.095
        return LinearGradient(
            stops: [
                .init(color: .clear, location: 0), .init(color: .black, location: (top + 40) / screen.height),
                .init(color: .black, location: bar - reach), .init(color: .black.opacity(isPile ? 0.40 : 0.10), location: bar),
                .init(color: .clear, location: bar + (isPile ? 0.07 : 0.015))
            ],
            startPoint: .top, endPoint: .bottom
        )
    }
}

/// Pulling back from the pile, or in on it.
private struct Receding: ViewModifier, Animatable {
    var distance: Double
    let isNear: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated var animatableData: Double {
        get { distance }
        set { distance = newValue }
    }

    func body(content: Content) -> some View {
        let away = isNear ? distance : 1 - distance
        content
            .scaleEffect(reduceMotion ? 1 : (isNear ? 1 - 0.42 * away : 1 + 0.42 * away))
            .blur(radius: reduceMotion ? 0 : away * 16)
            .opacity(1 - smoothstep(0.1, 0.8, away))
    }
}

@MainActor
private func sample(_ repository: MockJournalRepository, months: Bool = false) -> some View {
    let model = PagesViewModel(repository: repository, memory: ForgetfulPromptMemory())
    return PagesScreen(model: model, root: RootViewModel(repository: repository), startsOnMonths: months)
        .task { await model.load() }
        .background { AuraView(blend: MoodBlend(.calm)) }
}

#Preview("Populated") { sample(PreviewJournal.repository()) }
#Preview("Months") { sample(PreviewJournal.repository(), months: true) }
#Preview("Empty") { sample(PreviewJournal.empty()) }
#Preview("Loading") { sample(PreviewJournal.repository(.stalled)) }
#Preview("Loading months") { sample(PreviewJournal.repository(.stalled), months: true) }
#Preview("Error") { sample(PreviewJournal.repository(.failingReads(1))) }
#Preview("Unfinished draft") {
    sample(MockJournalRepository(PreviewJournal.entries, drafts: [.newPage: PreviewJournal.draft]))
}
