import SwiftUI

/// What is worth reviewing right now: one stone, one number, one button.
struct HomeScreen: View {
    let model: HomeViewModel

    @Environment(\.self) private var environment

    var body: some View {
        ZStack {
            switch model.state {
            case .loading: HomeSkeleton().transition(.focus)
            case .empty:
                StateMessage(stone: .mascot(.rough), title: "Nothing cut yet",
                             message: "Each word you learn cuts one facet into the stone. Try it with a sample deck.",
                             actionTitle: "Add the sample decks") { Task { await model.addSamples() } }
                    .transition(.focus)
            case .loaded(let decks): HomeStage(model: model, decks: decks).transition(.focus)
            case .failed(let failure): FailureMessage(failure: failure) { await model.retry() }.transition(.focus)
            }
        }
        .animation(environment.motion(Motion.focus), value: model.state.kind)
        .observing(model)
    }
}

private struct HomeStage: View {
    let model: HomeViewModel
    let decks: [HomeDeck]

    /// Which side the next stone comes from.
    @State private var heading: CGFloat = 1
    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @Environment(Router.self) private var router

    var body: some View {
        GeometryReader { proxy in
            let deck = model.focused ?? decks[0]
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    DeckTray(decks: decks, focus: deck.id) { go(to: $0) }
                    Spacer(minLength: 0)
                    StagedStone(deck: deck, width: proxy.size.width, heading: heading,
                                hasNeighbour: { model.neighbour($0) != nil }, step: step)
                    Spacer(minLength: 0)
                    words(deck)
                    WeekAhead(ahead: deck.ahead, today: deck.today)
                        .padding(.horizontal, Metrics.margin)
                        .padding(.top, 26)
                        .padding(.bottom, 20)
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .fadesUnderCrown()
    }

    private func words(_ deck: HomeDeck) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Headline(deck.headline)
                Text("\(deck.name). \(deck.detail)").textStyle(.body).foregroundStyle(palette.textQuiet.color)
            }
            .fixedSize(horizontal: false, vertical: true)
            .id(deck.id)
            .transition(.focus)
            Button(deck.action ?? "Nothing to review") { router.study = DeckRoute(deck: deck.id, stone: deck.stone) }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(deck.action == nil)
                .padding(.top, 22)
        }
        .padding(.horizontal, Metrics.margin)
    }

    private func step(_ way: Int) {
        guard let next = model.neighbour(way) else { return }
        go(to: next.id)
    }

    private func go(to id: HomeDeck.ID) {
        guard let from = decks.firstIndex(where: { $0.id == model.focus }), let to = decks.firstIndex(where: { $0.id == id }), from != to else { return }
        heading = to > from ? 1 : -1
        haptics?.tick()
        withAnimation(environment.motion(Motion.travel)) { model.focus = id }
    }
}

extension HomeDeck.Condition {
    var mood: Mood {
        switch self {
        case .untouched: .rough
        case .inProgress: .studying
        case .overdue: .dull
        case .finished: .brilliant
        }
    }
}

/// The stone in front. It rolls away sideways to bring on the next deck.
///
/// How far it has been pulled is kept here and not on the page, so that a moving finger has only this view worked out
/// again, and not the words and the other stones as well.
private struct StagedStone: View {
    var deck: HomeDeck
    var width: CGFloat
    /// Which side the next stone comes from.
    var heading: CGFloat
    var hasNeighbour: (Int) -> Bool
    var step: (Int) -> Void

    @State private var shift: CGFloat = 0
    @State private var hasPassed = false
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment

    var body: some View {
        let side = min(width * 0.75, 326)
        ZStack {
            StoneView(look: StoneLook(choice: deck.stone, share: deck.share, mood: deck.condition.mood), diameter: side,
                      entrance: [-0.2, 1.5 * Float(heading), 0])
                .id(deck.id)
                .transition(.roll(heading, distance: width))
        }
        .offset(x: shift)
        .frame(maxWidth: .infinity)
        .frame(height: side * 1.06)
        .contentShape(.rect)
        // The stone turns under the finger at the same time, so it rolls rather than slides.
        .simultaneousGesture(swipe)
        .accessibilityElement()
        .accessibilityLabel("\(deck.name), \(Int((deck.share * 100).rounded())) per cent known")
        .accessibilityHint("Swipe up or down to change deck")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(1)
            case .decrement: step(-1)
            @unknown default: break
            }
        }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                let across = value.translation.width, isOpen = hasNeighbour(across < 0 ? 1 : -1)
                // Pulls away reluctantly, and hardly at all when there is nothing beyond.
                shift = across * (isOpen ? 0.42 : 0.12)
                if hasPassed != (isOpen && abs(across) > 130) {
                    hasPassed.toggle()
                    haptics?.tick()
                }
            }
            .onEnded { value in
                let reach = value.predictedEndTranslation.width, isAcross = abs(reach) > abs(value.predictedEndTranslation.height)
                hasPassed = false
                if isAcross, abs(reach) > 210 { step(reach < 0 ? 1 : -1) }
                withAnimation(environment.motion(Motion.travel)) { shift = 0 }
            }
    }
}

/// The decks, each as its own small stone. The one in front is larger, in full light, and marked underneath.
private struct DeckTray: View {
    var decks: [HomeDeck]
    var focus: HomeDeck.ID
    var choose: (HomeDeck.ID) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    static let pitch: CGFloat = 62

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(decks) { deck in mark(deck).id(deck.id) }
                }
                .padding(.horizontal, Metrics.margin - 9)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .onChange(of: focus) { _, focus in
                withAnimation(environment.motion(Motion.travel)) { reader.scrollTo(focus) }
            }
        }
    }

    private func mark(_ deck: HomeDeck) -> some View {
        let isInFront = deck.id == focus
        return Button { choose(deck.id) } label: {
            StoneView(look: StoneLook(choice: deck.stone, share: deck.share, mood: isInFront ? .studying : .waiting, isMark: true),
                      diameter: 42, castsLight: false, isTouchable: false, entrance: .zero)
                .scaleEffect(isInFront ? 1 : 0.84)
                .frame(width: Self.pitch, height: 56)
                .overlay(alignment: .bottom) {
                    CutRectangle(corner: 1).fill(palette.text.color)
                        .frame(width: 18, height: 2)
                        .opacity(isInFront ? 1 : 0)
                }
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .animation(environment.motion(Motion.travel), value: isInFront)
        .accessibilityLabel(deck.name)
        .accessibilityValue(deck.headline)
        .accessibilityAddTraits(isInFront ? .isSelected : [])
    }
}

/// How many cards fall due on each of the next seven days.
private struct WeekAhead: View {
    var ahead: [Int]
    var today: Day

    var body: some View {
        let counts = Array(ahead.prefix(7))
        CutBars(values: counts.map(Double.init), lit: 0,
                labels: counts.indices.map { $0 == 0 ? "Today" : Wording.weekday(today + $0, .short) },
                captions: counts.map { $0 == 0 ? "" : "\($0)" })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Cards due in the next week")
            .accessibilityValue(Wording.days(counts.map { $0 == 0 ? nil : "\($0)" }, from: today) ?? "None")
    }
}

/// Rolls off one side while the next rolls on from the other.
private struct Rolled: ViewModifier {
    var amount: CGFloat
    var distance: CGFloat

    func body(content: Content) -> some View {
        content.offset(x: amount * distance).opacity(1 - Double(abs(amount)) * 0.9)
    }
}

private extension AnyTransition {
    static func roll(_ heading: CGFloat, distance: CGFloat) -> AnyTransition {
        .asymmetric(insertion: .modifier(active: Rolled(amount: heading, distance: distance), identity: Rolled(amount: 0, distance: distance)),
                    removal: .modifier(active: Rolled(amount: -heading, distance: distance), identity: Rolled(amount: 0, distance: distance)))
    }
}

/// Home before it has anything to say: the stone waits in the dark, and the words are bars of the same size.
private struct HomeSkeleton: View {
    var body: some View {
        Skeleton(label: "Loading your decks") {
            GeometryReader { proxy in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        ForEach(0..<4, id: \.self) { _ in
                            SkeletonBar(width: 34, height: 34).frame(width: DeckTray.pitch, height: 56)
                        }
                    }
                    .padding(.leading, -9)
                    Spacer(minLength: 0)
                    StoneView(look: .mascot(.waiting), diameter: min(proxy.size.width * 0.75, 326), isTouchable: false).frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                    SkeletonText("18 to review", .headline)
                    SkeletonText("Spanish verbs. About 4 minutes", .body).padding(.top, 6)
                    SkeletonBar(width: nil, height: 56).padding(.top, 22)
                    HStack(alignment: .bottom, spacing: 6) { ForEach(0..<7, id: \.self) { _ in SkeletonBar(width: nil, height: 22) } }
                        .padding(.top, 70).padding(.bottom, 43)
                }
                .padding(.horizontal, Metrics.margin)
            }
        }
    }
}

#if DEBUG
#Preview("Loaded") { PreviewStage(.loaded) { HomeScreen(model: $0.home) } }
#Preview("Loaded, light") { PreviewStage(.loaded, scheme: .light) { HomeScreen(model: $0.home) } }
#Preview("Empty") { PreviewStage(.empty) { HomeScreen(model: $0.home) } }
#Preview("Loading") { PreviewStage(.loading) { HomeScreen(model: $0.home) } }
#Preview("Empty, light") { PreviewStage(.empty, scheme: .light) { HomeScreen(model: $0.home) } }
#Preview("Loading, light") { PreviewStage(.loading, scheme: .light) { HomeScreen(model: $0.home) } }
#Preview("Error") { PreviewStage(.error) { HomeScreen(model: $0.home) } }
#Preview("Damaged") { PreviewStage(.damaged) { HomeScreen(model: $0.home) } }
#Preview("Error, light") { PreviewStage(.error, scheme: .light) { HomeScreen(model: $0.home) } }
#endif
