import SwiftUI

/// Every day as a point of light, as bright as the day was full. A finger reads them one
/// at a time; the words above say what it has found.
struct YearScreen: View {
    var model: YearViewModel

    @Environment(Router.self) private var router
    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LoadingStage(isLoading: model.state.isLoading) {
            YearSkeleton(year: model.openingYear)
        } content: {
            switch model.state {
            case .loading:
                EmptyView()
            case .empty:
                StateMessage(state: .asleep, title: "Nothing recorded yet",
                             message: "Each day you do something becomes a point of light here.",
                             actionTitle: "Add a habit") { router.sheet = .create }
            case .failed(let failure):
                StateMessage(failure: failure, retry: model.retry) { router.sheet = .confirmStartOver }
            case .loaded(let content):
                loaded(content)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task { await model.observe() }
        .onChange(of: router.yearChoice, initial: true) { _, habit in
            guard let habit else { return }
            model.show(habit)
            router.yearChoice = nil
        }
        .onDisappear { model.select(nil) }
    }

    private func loaded(_ content: YearContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(content)
                .modifier(YearLayout.HeaderInsets())
            YearField(days: content.days, today: content.today, selected: model.selected, onSelect: model.select)
                // A new year or a new habit is a new picture, not the old one rearranged.
                .id("\(content.year) \(content.choice.name)")
                .transition(.blurFade)
                .modifier(YearLayout.FieldInsets())
                .modifier(YearAccessibility(model: model, content: content) { router.sheet = .day($0) })
            choices(content)
        }
        .animation(environment.motion(Motion.fade), value: content)
    }

    private func header(_ content: YearContent) -> some View {
        HStack(alignment: .top, spacing: Metrics.small) {
            VStack(alignment: .leading, spacing: Metrics.hair) {
                Text(model.selected.map(Wording.fullDate) ?? String(content.year))
                    .textStyle(.title).foregroundStyle(palette.text.color)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(model.reading ?? content.summary)
                    .textStyle(.body).foregroundStyle(palette.textQuiet.color)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.55)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                if let day = model.selected {
                    IconButton(icon: .forward, label: "Open this day") { router.sheet = .day(day) }
                } else {
                    if content.hasEarlier { IconButton(icon: .back, label: "Year before") { model.turn(by: -1) } }
                    if content.hasLater { IconButton(icon: .forward, label: "Year after") { model.turn(by: 1) } }
                }
            }
            .offset(x: 10)
        }
        // The words change under a moving finger, so nothing below them may move.
        .frame(minHeight: YearLayout.headerHeight, alignment: .top)
    }

    private func choices(_ content: YearContent) -> some View {
        ScrollView(.horizontal) {
            WordChoice(options: content.choices, selection: Binding { content.choice } set: { model.show($0.id) }, isLine: true) { $0.name }
                .padding(.horizontal, Metrics.margin)
        }
        .scrollIndicators(.hidden)
        .mask { YearLayout.StripFade() }
        // Named as a group. A label alone would make the strip one element and hide its buttons.
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Habit shown")
    }
}

/// Shared by the year and its skeleton, so that the lights come on where the dark ones were.
enum YearLayout {
    static let headerHeight: CGFloat = 68

    struct HeaderInsets: ViewModifier {
        func body(content: Content) -> some View {
            content.padding(.horizontal, Metrics.margin).padding(.top, Metrics.small + 10)
        }
    }

    struct FieldInsets: ViewModifier {
        func body(content: Content) -> some View {
            content.padding(.horizontal, Metrics.margin - 4).padding(.top, Metrics.large).padding(.bottom, Metrics.medium)
        }
    }

    /// Lets the strip of habits run off both edges of the screen.
    struct StripFade: View {
        var body: some View {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06),
                                   .init(color: .black, location: 0.9), .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
        }
    }
}

/// Lets the year be read a day or a month at a time without seeing it.
private struct YearAccessibility: ViewModifier {
    var model: YearViewModel
    var content: YearContent
    var onOpen: (Day) -> Void

    func body(content view: Content) -> some View {
        view
            .accessibilityElement()
            .accessibilityLabel("Days of \(String(content.year))")
            .accessibilityValue(model.selected.map { "\(Wording.fullDate($0)), \(model.reading ?? "")" } ?? content.summary)
            .accessibilityAdjustableAction { model.step(by: $0 == .increment ? 1 : -1) }
            .accessibilityAction(named: "Open this day") { onOpen(model.selected ?? content.today) }
            .accessibilityAction(named: "Back a month") { model.step(by: -30) }
            .accessibilityAction(named: "Forward a month") { model.step(by: 30) }
    }
}

#if DEBUG
#Preview("Loaded") { PreviewStage(.loaded) { YearScreen(model: $0.year) } }
#Preview("Loading") { PreviewStage(.loading) { YearScreen(model: $0.year) } }
#Preview("Empty") { PreviewStage(.empty) { YearScreen(model: $0.year) } }
#Preview("Failed") { PreviewStage(.error) { YearScreen(model: $0.year) } }
#endif
